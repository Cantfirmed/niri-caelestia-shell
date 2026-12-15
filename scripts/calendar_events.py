#!/usr/bin/env python3
"""Expand a single untrusted feed in a disposable, resource-limited process."""

import hashlib
import json
import re
import resource
import sys
from datetime import date, datetime, time, timedelta
from urllib.parse import urlsplit

try:
    import recurring_ical_events
    from icalendar import Calendar
except ImportError:
    sys.exit(3)


DAY = timedelta(days=1)
LINK = re.compile(r'''https?://[^\s<>"'\\]+''', re.IGNORECASE)
CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]")


def millis(value):
    # timestamp() treats floating wall times as local, including local DST rules.
    if not isinstance(value, datetime):
        value = datetime.combine(value, time.min)
    return int(value.timestamp() * 1000)


def text(component, key, limit):
    return CONTROL.sub('', str(component.get(key, ''))[:limit]).strip()


def meeting_url(event, location, description):
    for key in ('CONFERENCE', 'X-GOOGLE-CONFERENCE', 'X-MICROSOFT-SKYPETEAMSMEETINGURL', 'URL'):
        value = str(event.get(key, '')).strip()
        if LINK.fullmatch(value) and safe_link(value):
            return value
    for field in (location, description):
        for match in LINK.finditer(field):
            value = match.group().rstrip('.,;:!)]}')
            if safe_link(value):
                return value
    return ''


def safe_link(value):
    if len(value) > 4096 or CONTROL.search(value):
        return False
    try:
        url = urlsplit(value)
        return url.hostname and url.username is None and url.port != 0
    except ValueError:
        return False


def expand(data, source_id, windows):
    data = data.removeprefix(b'\xef\xbb\xbf').strip()
    if data[:15].upper() != b'BEGIN:VCALENDAR' or data[-13:].upper() != b'END:VCALENDAR':
        raise ValueError('incomplete calendar')
    calendar = Calendar.from_ical(data)
    for component in calendar.walk('VEVENT'):
        if component.errors:
            raise ValueError('invalid event fields')
        if 'DTSTART' not in component and component.get('STATUS') == 'CANCELLED':
            # Some providers send only the original slot for a cancellation.
            component['DTSTART'] = component['RECURRENCE-ID']
        if 'DTSTART' not in component:
            raise ValueError('missing start')
        if 'UID' not in component:
            component.add('UID', hashlib.sha256(component.to_ical()).hexdigest())

    query = recurring_ical_events.of(calendar)
    events = {}
    for first, last in windows:
        first, last = date.fromisoformat(first), date.fromisoformat(last)
        lower, upper = millis(first), millis(last)
        # A foreign-zone event may fall on a different calendar day locally.
        for occurrence in query.occurrences_between(first - 2 * DAY, last + 2 * DAY):
            start, end = millis(occurrence.start), millis(occurrence.end)
            if start >= upper or (start < lower and end <= lower):
                continue
            event = occurrence.as_component(keep_recurrence_attributes=False)
            if str(event.get('STATUS', '')).upper() == 'CANCELLED':
                continue
            identity = source_id + ':' + occurrence.id.to_string()
            event_id = hashlib.sha256(identity.encode()).hexdigest()
            if event_id in events:
                continue
            location = text(event, 'LOCATION', 1024)
            description = text(event, 'DESCRIPTION', 8192)
            events[event_id] = dict(id=event_id, sourceId=source_id,
                                    title=text(event, 'SUMMARY', 512), location=location,
                                    description=description, url=meeting_url(event, location, description),
                                    start=start, end=end, allDay=not isinstance(occurrence.start, datetime))
            if len(events) > 5000:
                raise ValueError('too many occurrences')
    name = text(calendar, 'X-WR-CALNAME', 80) or text(calendar, 'NAME', 80)
    return dict(name=name, events=list(events.values()))


if __name__ == '__main__':
    # A tiny ICS can generate an enormous recurrence set. Never let it exhaust
    # the shell process or replace the last known good copy in the database.
    resource.setrlimit(resource.RLIMIT_AS, (384 << 20, 384 << 20))
    resource.setrlimit(resource.RLIMIT_CPU, (4, 4))
    result = expand(sys.stdin.buffer.read(), sys.argv[1], json.loads(sys.argv[2]))
    encoded = json.dumps(result, ensure_ascii=False, separators=(',', ':')).encode()
    if len(encoded) > 8 << 20:
        sys.exit(1)
    sys.stdout.buffer.write(encoded)
