#!/usr/bin/env python3
"""Exercise the calendar JSON boundary with isolated storage and loopback TLS."""

import json
import os
import sqlite3
import ssl
import subprocess
import tempfile
import threading
import unittest
from datetime import datetime, timedelta
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from zoneinfo import ZoneInfo


SCRIPT = Path(__file__).with_name('calendar_sync.py')


def calendar(*events):
    body = ''.join(f'BEGIN:VEVENT\n{event}\nEND:VEVENT\n' for event in events)
    return f'BEGIN:VCALENDAR\nVERSION:2.0\nX-WR-CALNAME:Work\n{body}END:VCALENDAR\n'.replace('\n', '\r\n').encode()


def epoch(value):
    return int(datetime.fromisoformat(value).timestamp() * 1000)


class CalendarTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.env = dict(os.environ, XDG_DATA_HOME=temp.name, TZ='America/New_York')
        self.file = self.root / 'Personal calendar.ics'

    def request(self, action, months=None, **fields):
        payload = dict(action=action, months=months or ['2024-03'], **fields)
        result = subprocess.run(['/usr/bin/python3', '-I', SCRIPT], env=self.env,
                                input=json.dumps(payload) + '\n', text=True,
                                capture_output=True, timeout=9, check=True)
        self.assertEqual(result.stderr, '')
        self.assertNotIn('secret-token', result.stdout)
        return json.loads(result.stdout)

    def add(self, *events):
        self.file.write_bytes(calendar(*events))
        result = self.request('add', source=str(self.file), name='', color='#123abc')
        self.assertEqual(result['error'], '')
        return result

    def test_exceptions_and_timezone(self):
        result = self.add('''UID:call
SUMMARY:Call
DTSTART;TZID=America/New_York:20240303T090000
DURATION:PT30M
RRULE:FREQ=WEEKLY;COUNT=5
EXDATE;TZID=America/New_York:20240317T090000
RDATE;TZID=America/New_York:20240402T090000''', '''UID:call
RECURRENCE-ID;TZID=America/New_York:20240324T090000
DTSTART:20240324T150000Z
DTEND:20240324T160000Z
SUMMARY:Moved
SEQUENCE:2''', '''UID:call
RECURRENCE-ID;TZID=America/New_York:20240331T090000
STATUS:CANCELLED
SEQUENCE:2''')
        events = result['events']
        self.assertEqual([(e['title'], e['start']) for e in events], [
            ('Call', epoch('2024-03-03T14:00+00:00')), ('Call', epoch('2024-03-10T13:00+00:00')),
            ('Moved', epoch('2024-03-24T15:00+00:00')), ('Call', epoch('2024-04-02T13:00+00:00'))])
        self.assertEqual(events[1]['end'] - events[1]['start'], 1800000)
        self.assertEqual(len({e['id'] for e in events}), 4)
        self.assertEqual(events, self.request('load')['events'])

    def test_local_midnights_floating_and_links(self):
        events = self.add('''UID:trip
SUMMARY:Trip
DTSTART;VALUE=DATE:20240309
DTEND;VALUE=DATE:20240312''', '''UID:meal
SUMMARY:Lunch\\, team
DTSTART:20240310T120000
DESCRIPTION:Room A\\nJoin https://meet.example/
 session?t=2.
URL:javascript:alert(1)''', '''UID:day
DTSTART;VALUE=DATE:20240313
URL:https://user:pass@example.com/''')['events']
        trip, meal, day = events
        self.assertTrue(trip['allDay'])
        self.assertEqual(trip['start'], epoch('2024-03-09T00:00-05:00'))
        self.assertEqual(trip['end'], epoch('2024-03-12T00:00-04:00'))
        self.assertEqual(day['end'], epoch('2024-03-14T00:00-04:00'))
        self.assertEqual(day['url'], '')
        self.assertFalse(meal['allDay'])
        self.assertEqual(meal['start'], epoch('2024-03-10T12:00-04:00'))
        self.assertEqual(meal['title'], 'Lunch, team')
        self.assertEqual(meal['url'], 'https://meet.example/session?t=2')

    def test_all_day_recurrence_and_embedded_timezone(self):
        data = calendar('''UID:anniversary
DTSTART;VALUE=DATE:20230310
DURATION:P2D
RRULE:FREQ=YEARLY''', '''UID:early
DTSTART;TZID=Test/Fixed:20240311T070000
DTEND;TZID=Test/Fixed:20240311T080000''')
        zone = '''BEGIN:VTIMEZONE
TZID:Test/Fixed
BEGIN:STANDARD
DTSTART:19700101T000000
TZOFFSETFROM:+0530
TZOFFSETTO:+0530
END:STANDARD
END:VTIMEZONE
'''.replace('\n', '\r\n').encode()
        self.file.write_bytes(data.replace(b'BEGIN:VEVENT', zone + b'BEGIN:VEVENT', 1))
        result = self.request('add', source=str(self.file))
        self.assertEqual(result['error'], '')
        day, timed = result['events'][:2]
        self.assertTrue(day['allDay'])
        self.assertEqual(day['start'], epoch('2024-03-10T00:00-05:00'))
        self.assertEqual(day['end'], epoch('2024-03-12T00:00-04:00'))
        self.assertEqual(timed['start'], epoch('2024-03-11T01:30+00:00'))

    def test_rolling_window_and_overlap(self):
        today = datetime.now(ZoneInfo('America/New_York')).date()
        start = today + timedelta(days=70)
        result = self.add(f'''UID:future
DTSTART;VALUE=DATE:{start:%Y%m%d}
RRULE:FREQ=WEEKLY;INTERVAL=2;COUNT=7''', '''UID:span
DTSTART;VALUE=DATE:20240101
DTEND;VALUE=DATE:20240501''')
        events = result['events']
        self.assertEqual(len(events), 3)
        self.assertEqual(events[0]['start'], epoch('2024-01-01T00:00-05:00'))
        self.assertEqual(events, self.request('load', months=['2024-03', '2024-04'])['events'])

    def test_cache_survives_invalid_refresh_and_visibility_changes(self):
        first = self.add('UID:a\nDTSTART:20240310T160000Z\nSUMMARY:Lunch',
                         'UID:b\nDTSTART:20240620T160000Z\nSUMMARY:Picnic')
        source = first['sources'][0]
        key = source['id']
        self.assertEqual(source['path'], str(self.file))
        self.assertEqual(source['name'], 'Work')
        self.file.write_bytes(calendar('UID:x\nDTSTART:bad'))
        failed = self.request('refresh', id=key)
        self.assertEqual(failed['sources'][0]['error'], 'format')
        self.assertEqual(failed['sources'][0]['updated'], source['updated'])
        self.assertEqual(failed['events'], first['events'])
        self.file.unlink()
        self.assertEqual(self.request('refresh')['sources'][0]['error'], 'file')
        hidden = self.request('update', id=key, name='Family', enabled=False, color='#00ccee')
        self.assertEqual(hidden['events'], [])
        self.request('settings', reminders=True, indicator=False)
        self.assertEqual(self.request('load')['events'], [])
        restored = self.request('update', id=key, enabled=True, months=['2024-06'])
        self.assertEqual(restored['sources'][0]['name'], 'Family')
        self.assertEqual(restored['sources'][0]['color'], '#00ccee')
        self.assertTrue(restored['reminders'])
        self.assertFalse(restored['indicator'])
        self.assertEqual([e['title'] for e in restored['events']], ['Picnic'])
        self.request('update', id=key, enabled=False)
        self.file.write_bytes(calendar('UID:a\nDTSTART:20240310T160000Z\nSUMMARY:Rescheduled'))
        shown = self.request('update', id=key, enabled=True)
        self.assertEqual([e['title'] for e in shown['events']], ['Rescheduled'])
        self.assertEqual(shown['sources'][0]['error'], '')
        self.request('remove', id=key)
        self.assertEqual(self.request('load')['sources'], [])

    def test_future_dates_preserve_existing_settings(self):
        directory = self.root / 'niri-caelestia/calendars'
        directory.mkdir(parents=True)
        with sqlite3.connect(directory / 'calendar.sqlite3') as db:
            db.execute('CREATE TABLE settings (reminders INTEGER, indicator INTEGER)')
            db.execute('INSERT INTO settings VALUES (1, 0)')
        previous = self.request('load')
        self.assertTrue(previous['futureDates'])
        self.assertTrue(previous['reminders'])
        self.assertFalse(previous['indicator'])
        self.request('settings', futureDates=False)
        self.request('settings', indicator=True)
        restored = self.request('load')
        self.assertFalse(restored['futureDates'])
        self.assertTrue(restored['indicator'])
        self.assertTrue(restored['reminders'])

    def test_rejects_bad_sources_and_oversize_data(self):
        for address in ('http://example.test/secret-token', 'file:///tmp/x.ics',
                        'https://user:secret-token@example.test/x', 'relative.ics'):
            self.assertEqual(self.request('add', source=address)['error'], 'invalid')
        with self.file.open('wb') as stream:
            stream.truncate((8 << 20) + 1)
        self.assertEqual(self.request('add', source=str(self.file))['error'], 'size')
        self.file.write_bytes(b'<!DOCTYPE html><html>secret-token</html>')
        self.assertEqual(self.request('add', source=str(self.file))['error'], 'format')
        self.assertEqual(self.request('load')['sources'], [])

    def test_https_webcal_and_offline(self):
        cert, key = self.root / 'cert.pem', self.root / 'key.pem'
        subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1',
                        '-subj', '/CN=localhost', '-addext', 'subjectAltName=IP:127.0.0.1',
                        '-out', cert, '-keyout', key], check=True, capture_output=True)
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(cert, key)
        self.env['SSL_CERT_FILE'] = str(cert)
        requests = []

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, fmt, *args):
                requests.append(self.path)

            def do_GET(self):
                if self.path == '/oversize':
                    self.send_response(200)
                    self.send_header('Content-Length', str(9 << 20))
                elif self.path == '/downgrade':
                    self.send_response(302)
                    self.send_header('Location', 'http://127.0.0.1/secret-token')
                elif self.path == '/feed?secret-token':
                    self.send_response(302)
                    self.send_header('Location', '/calendar')
                else:
                    body = calendar(f'UID:secret-token\nDTSTART:20240315T130000Z\nSUMMARY:Call\nURL:{url}')
                    self.send_response(200)
                    self.send_header('Content-Length', str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                    return
                self.end_headers()

        with HTTPServer(('127.0.0.1', 0), Handler) as server:
            server.socket = tls.wrap_socket(server.socket, server_side=True)
            address = f'https://127.0.0.1:{server.server_port}'
            url = address + '/feed?secret-token'
            thread = threading.Thread(target=server.serve_forever, args=(0.05,))
            thread.start()
            try:
                added = self.request('add', source=url.replace('https:', 'webcal:'))
                self.assertEqual(added['error'], '')
                self.assertEqual(added['events'][0]['url'], '')
                self.assertEqual(self.request('add', source=url)['error'], 'duplicate')
                self.assertEqual(self.request('add', source=address + '/oversize')['error'], 'size')
                self.assertEqual(self.request('add', source=address + '/downgrade')['error'], 'invalid')
                self.assertEqual(self.request('load')['events'], added['events'])
                self.assertEqual(requests, ['/feed?secret-token', '/calendar', '/oversize', '/downgrade'])
            finally:
                server.shutdown()
                thread.join()
        private = self.root / 'niri-caelestia/calendars'
        self.assertEqual(private.stat().st_mode & 0o777, 0o700)
        for entry in private.iterdir():
            self.assertEqual(entry.stat().st_mode & 0o777, 0o600)
        offline = self.request('refresh')
        self.assertEqual(offline['sources'][0]['error'], 'network')
        self.assertEqual(offline['events'], added['events'])
        self.assertEqual(self.request('load')['events'], added['events'])


if __name__ == '__main__':
    unittest.main()
