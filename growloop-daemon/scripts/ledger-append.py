#!/usr/bin/env python3
"""Append one run row to the self-improve ledger.

Lives here (not as a raw shell `>>`) because the permission allowlist grants
Bash(python3 $HOME/.growloop/scripts/*) but not writes to ~/.claude — so a
headless cron run can call this while a bare redirect is denied.

Usage: ledger-append.py '<json object>'
Emits COMPACT json (no space after ':') — cron-run.sh greps for "date":"YYYY-MM-DD".
"""
import json, sys
from datetime import date
from pathlib import Path

LEDGER = Path.home() / '.claude/self-improve-state.jsonl'
FIELDS = ('date', 'new', 'regressions', 'retired', 'wins',
          'files_changed', 'asked', 'quiet')

row = json.loads(sys.argv[1])
row.setdefault('date', date.today().isoformat())
missing = [f for f in FIELDS if f not in row]
if missing:
    sys.exit(f'ledger-append: missing required field(s): {", ".join(missing)}')

with LEDGER.open('a') as fh:
    fh.write(json.dumps(row, separators=(',', ':'), ensure_ascii=False) + '\n')
print(f'ledger += {row["date"]}')
