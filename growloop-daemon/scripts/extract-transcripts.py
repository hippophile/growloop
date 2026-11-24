#!/usr/bin/env python3
"""
growloop transcript extraction — one contained, pre-approvable entry point.
Reads recent session transcripts, prints excerpts grouped by PROJECT so insights
can be routed to the right per-project memory dir.

Guards:
- skips sidechain (subagent) transcripts
- skips self-improve sessions entirely (no feedback loop: the skill must never
  re-learn its own conclusions as "user patterns")
- takes the TAIL of each session (recent corrections), not the head
- user messages are primary (400 chars); assistant capped at 150 — patterns
  should come from what the user said, not from Claude's own phrasing
"""
import json
import glob
import sys
from datetime import datetime
from pathlib import Path

MAX_SESSIONS = 15
TAIL_PER_SESSION = 40
TOTAL_CAP = 250

def session_messages(path):
    msgs = []
    with open(path) as f:
        for line in f:
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            role = obj.get('type', '')
            if role not in ('user', 'assistant') or obj.get('isSidechain'):
                continue
            content = obj.get('content')  # dual-format: old top-level or new message.content
            if content is None and isinstance(obj.get('message'), dict):
                content = obj['message'].get('content')
            if isinstance(content, list):
                text = ' '.join(b.get('text', '') for b in content
                                if isinstance(b, dict) and b.get('type') == 'text')
            else:
                text = str(content or '')
            text = text.strip()
            if not text or len(text) <= 10:
                continue
            if '[search-mode]' in text or '[analyze-mode]' in text:
                continue
            cap = 400 if role == 'user' else 150
            msgs.append(f"[{role}]: {text[:cap]}")
    return msgs

def main():
    paths = sorted(
        (p for p in glob.glob(str(Path.home() / '.claude/projects/*/*.jsonl'))),
        key=lambda p: Path(p).stat().st_mtime, reverse=True)[:MAX_SESSIONS]

    total = 0
    for path in paths:
        if total >= TOTAL_CAP:
            break
        msgs = session_messages(path)
        # Feedback-loop guard: drop sessions that ARE self-improve runs, including
        # the `claude --print` analyze subprocess, whose transcript lands in the same dir.
        head = ' '.join(msgs[:6]).lower()
        if 'self-improve' in head or 'analyze these claude code conversation excerpts' in head:
            continue
        if not msgs:
            continue
        project = Path(path).parent.name  # e.g. -home-user-Desktop-CODING-myproject
        when = datetime.fromtimestamp(Path(path).stat().st_mtime).strftime('%Y-%m-%d')
        tail = msgs[-TAIL_PER_SESSION:]
        total += len(tail)
        print(f"=== project: {project} | session of {when} ===")
        print('\n'.join(tail))
        print()

if __name__ == '__main__':
    sys.exit(main())
