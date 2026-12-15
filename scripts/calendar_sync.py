#!/usr/bin/env python3
"""One line of JSON in and one agenda snapshot out. Never put feed URLs in argv."""

import json
import os
import re
import signal
import sqlite3
import stat
import subprocess
import sys
import time
import uuid
from contextlib import closing
from datetime import date, timedelta
from http.client import HTTPException, HTTPSConnection
from pathlib import Path
from urllib.parse import urljoin, urlsplit


MAX_BYTES = 8 << 20
VENV = Path.home() / '.local/share/niri-caelestia/calendar-venv/bin/python'
WORKER = Path(__file__).with_name('calendar_events.py')


class CalendarError(Exception):
    """Only fixed, non-sensitive status codes cross the UI boundary."""


def windows(months):
    today = date.today()
    ranges = [(today, today + timedelta(days=91))]
    if not isinstance(months, list) or len(months) > 24:
        raise CalendarError('invalid')
    for month in months:
        try:
            first = date.fromisoformat(f'{month}-01')
            following = (first + timedelta(days=31)).replace(day=1)
            ranges.append((first - timedelta(days=7), following + timedelta(days=7)))
        except (ValueError, OverflowError) as exc:
            raise CalendarError('invalid') from exc
    merged = []
    for first, last in sorted(ranges):
        if merged and first <= merged[-1][1]:
            merged[-1][1] = max(last, merged[-1][1])
        else:
            merged.append([first, last])
    return json.dumps(merged, default=date.isoformat)


def subscription(value):
    try:
        url = urlsplit(value)
        if (url.scheme not in ('webcal', 'https') or not url.hostname or url.username is not None
                or url.port == 0 or re.search(r'[\s\x00-\x1f\x7f\\]', value)):
            raise CalendarError('invalid')
        return url._replace(scheme='https', fragment='').geturl()
    except ValueError as exc:
        raise CalendarError('invalid') from exc


def read_feed(stream):
    data = stream.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise CalendarError('size')
    return data


def download(address):
    for _ in range(5):
        url = urlsplit(address)
        target = url._replace(scheme='', netloc='').geturl()
        if not target.startswith('/'):
            target = '/' + target
        with closing(HTTPSConnection(url.hostname, url.port, timeout=6)) as connection:
            connection.request('GET', target, headers={'Accept': 'text/calendar, */*;q=0.1'})
            with connection.getresponse() as response:
                if response.status in (301, 302, 303, 307, 308) and response.getheader('Location'):
                    address = subscription(urljoin(address, response.getheader('Location')))
                    continue
                if response.status != 200:
                    raise CalendarError('network')
                if response.length is not None and response.length > MAX_BYTES:
                    raise CalendarError('size')
                data = read_feed(response)
                if response.length:
                    raise CalendarError('network')
                return data
    raise CalendarError('network')


def timeout(signum, frame):
    raise TimeoutError


def fetch(address):
    # Socket timeouts alone do not bound slow responses or a redirect chain.
    signal.alarm(12)
    try:
        if address.startswith('/'):
            with open(address, 'rb', opener=lambda p, flags: os.open(p, flags | os.O_NONBLOCK)) as stream:
                if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
                    raise CalendarError('file')
                return read_feed(stream)
        return download(address)
    except (OSError, ValueError, HTTPException) as exc:
        raise CalendarError('file' if address.startswith('/') else 'network') from exc
    finally:
        signal.alarm(0)


def expand(source, data, ranges):
    try:
        parsed = subprocess.run([VENV if VENV.is_file() else sys.executable, '-I', WORKER,
                                 source['id'], ranges], input=data, timeout=6,
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except subprocess.TimeoutExpired as exc:
        raise CalendarError('format') from exc
    if parsed.returncode:
        raise CalendarError('dependencies' if parsed.returncode == 3 else 'format')
    result = json.loads(parsed.stdout)
    # A provider may echo the subscription link in calendar or event metadata.
    if not source['local']:
        private = source['address'].split('://', 1)[1]
        if private in result['name']:
            result['name'] = ''
        for event in result['events']:
            for key in ('title', 'location', 'description', 'url'):
                if private in event[key]:
                    event[key] = ''
    return result


def database():
    data = os.environ.get('XDG_DATA_HOME') or Path.home() / '.local/share'
    directory = Path(data) / 'niri-caelestia/calendars'
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory.chmod(0o700)
    path = directory / 'calendar.sqlite3'
    db = sqlite3.connect(path)
    path.chmod(0o600)
    db.row_factory = sqlite3.Row
    db.execute('PRAGMA secure_delete=ON')
    db.execute('''CREATE TABLE IF NOT EXISTS calendars (
        id TEXT PRIMARY KEY, address TEXT UNIQUE, name TEXT, color TEXT,
        enabled INTEGER, updated INTEGER, error TEXT, feed BLOB)''')
    db.execute('CREATE TABLE IF NOT EXISTS settings (reminders INTEGER, indicator INTEGER)')
    if not any(row['name'] == 'future_dates' for row in db.execute('PRAGMA table_info(settings)')):
        db.execute('ALTER TABLE settings ADD COLUMN future_dates INTEGER NOT NULL DEFAULT 1')
    return db


def boolean(request, key, fallback):
    value = request.get(key, fallback)
    if not isinstance(value, bool):
        raise CalendarError('invalid')
    return value


def style(request, source):
    name = request.get('name', source['name'])
    color = request.get('color', source['color'])
    if (not isinstance(name, str) or len(name) > 80 or not isinstance(color, str)
            or not re.fullmatch(r'#[0-9a-fA-F]{6}', color)):
        raise CalendarError('invalid')
    if not source['local'] and source['address'].split('://', 1)[1] in name:
        raise CalendarError('invalid')
    return name.strip(), color


def add(db, request, ranges):
    address = request.get('source')
    if not isinstance(address, str) or not address or '\x00' in address:
        raise CalendarError('invalid')
    local = address.startswith('/')
    address = os.path.normpath(address) if local else subscription(address.strip())
    if db.execute('SELECT 1 FROM calendars WHERE address=?', (address,)).fetchone():
        raise CalendarError('duplicate')
    source = dict(id=uuid.uuid4().hex, address=address, local=local, name='', color='#4285f4')
    name, color = style(request, source)
    data = fetch(address)
    result = expand(source, data, ranges)
    fallback = Path(address).stem if local else urlsplit(address).hostname
    source.update(name=name or result['name'] or fallback[:80], color=color, enabled=True,
                  updated=int(time.time() * 1000), error='')
    db.execute('INSERT INTO calendars VALUES (?, ?, ?, ?, 1, ?, ?, ?)',
               (source['id'], address, source['name'], color, source['updated'], '', data))
    return source, result['events']


def refresh_source(db, source, ranges):
    try:
        data = fetch(source['address'])
        events = expand(source, data, ranges)['events']
    except CalendarError as exc:
        source['error'] = str(exc)
        db.execute('UPDATE calendars SET error=? WHERE id=?', (source['error'], source['id']))
        return None
    source.update(updated=int(time.time() * 1000), error='')
    db.execute('UPDATE calendars SET updated=?, error=?, feed=? WHERE id=?',
               (source['updated'], '', data, source['id']))
    return events


def sync(db, request):
    action = request.get('action')
    ranges = windows(request.get('months', []))
    settings = db.execute('SELECT reminders, indicator, future_dates FROM settings').fetchone()
    reminders, indicator, future_dates = map(bool, settings or (False, True, True))
    sources = {}
    for row in db.execute('SELECT id, address, name, color, enabled, updated, error FROM calendars ORDER BY rowid'):
        sources[row['id']] = dict(row, local=row['address'].startswith('/'), enabled=bool(row['enabled']))

    error = ''
    events = []
    added = None
    refresh = set()
    try:
        if action == 'add':
            added, events = add(db, request, ranges)
            sources[added['id']] = added
        elif action == 'settings':
            reminders, indicator, future_dates = (
                boolean(request, 'reminders', reminders),
                boolean(request, 'indicator', indicator),
                boolean(request, 'futureDates', future_dates),
            )
            db.execute('INSERT OR REPLACE INTO settings (rowid, reminders, indicator, future_dates) VALUES (1, ?, ?, ?)',
                       (reminders, indicator, future_dates))
        elif action == 'refresh' and 'id' not in request:
            refresh = {key for key, source in sources.items() if source['enabled']}
        elif action in ('update', 'remove', 'refresh'):
            key = request.get('id')
            if not isinstance(key, str) or key not in sources:
                raise CalendarError('missing')
            source = sources[key]
            if action == 'remove':
                db.execute('DELETE FROM calendars WHERE id=?', (key,))
                del sources[key]
            elif action == 'refresh':
                refresh.add(key)
            else:
                name, color = style(request, source)
                if not name:
                    raise CalendarError('invalid')
                enabled = boolean(request, 'enabled', source['enabled'])
                if enabled and not source['enabled']:
                    refresh.add(key)
                source.update(name=name, color=color, enabled=enabled)
                db.execute('UPDATE calendars SET name=?, color=?, enabled=? WHERE id=?', (name, color, enabled, key))
        elif action != 'load':
            raise CalendarError('invalid')
    except CalendarError as exc:
        error = str(exc)

    for key, source in sources.items():
        current = refresh_source(db, source, ranges) if key in refresh else None
        if source['enabled'] and source is not added:
            if current is None:
                data = db.execute('SELECT feed FROM calendars WHERE id=?', (key,)).fetchone()[0]
                try:
                    current = expand(source, data, ranges)['events']
                except CalendarError as exc:
                    source['error'] = str(exc)
            if current:
                events.extend(current)
        address = source.pop('address')
        if source['local']:
            source['path'] = address
    events.sort(key=lambda event: event['start'])
    return dict(sources=list(sources.values()), reminders=reminders, indicator=indicator,
                futureDates=future_dates, events=events, error=error)


def main():
    os.umask(0o077)
    signal.signal(signal.SIGALRM, timeout)
    failure = dict(sources=[], events=[], reminders=False, indicator=True, futureDates=True, error='invalid')
    try:
        request = json.loads(sys.stdin.buffer.readline(65537))
        if not isinstance(request, dict):
            return failure
        with closing(database()) as db, db:
            return sync(db, request)
    except CalendarError as exc:
        failure['error'] = str(exc)
    except (OSError, sqlite3.Error):
        failure['error'] = 'storage'
    except (UnicodeError, json.JSONDecodeError, RecursionError):
        failure['error'] = 'invalid'
    return failure


if __name__ == '__main__':
    print(json.dumps(main(), separators=(',', ':')))
