#!/usr/bin/env bash
set -euo pipefail

venv="$HOME/.local/share/niri-caelestia/calendar-venv"
/usr/bin/python3 -m venv "$venv"
"$venv/bin/python" -m pip install 'icalendar>=7.3,<8' 'recurring-ical-events>=3.10,<4'
