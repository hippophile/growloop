import os
import json
import sys
#!/usr/bin/env python3
"""growloop weekly-review — merged dev-report + learning-path.

Usage: weekly-review.py report|learning
Cron calls this directly (no `claude --print "/skill"` wrapper layer — the LLM
step is the `claude --print` call inside). Manual trigger: /weekly-review skill.
"""
import subprocess, json, os, sys
from pathlib import Path
from datetime import datetime, timedelta

sys.path.insert(0, str(Path(__file__).resolve().parent))
import config

def gui_env():
    env = os.environ.copy()
    env.setdefault('DISPLAY', ':0')
    try:
        dbus = subprocess.check_output(
            ['bash', '-c', 'cat /proc/$(pgrep -u $USER gnome-session | head -1)/environ 2>/dev/null | tr "\\0" "\\n" | grep DBUS_SESSION_BUS_ADDRESS | cut -d= -f2-'],
            text=True).strip()
        if dbus:
            env['DBUS_SESSION_BUS_ADDRESS'] = dbus
    except Exception:
        pass
    return env

def run_claude(prompt, env):
    r = subprocess.run(config.claude_cmd(prompt),
                       capture_output=True, text=True, env=env)
    return r.stdout.strip() if r.returncode == 0 else None

def save_and_notify(text, subdir, fname, popup_title, popup_text, env):
    d = Path(os.environ.get('OBSIDIAN_VAULT', str(Path.home() / 'Documents/Obsidian Vault'))) / f'Claude/{subdir}'
    d.mkdir(parents=True, exist_ok=True)
    (d / f'{fname}.md').write_text(text + '\n')
    print(text)
    if sys.platform == 'darwin':
        subprocess.run(['osascript', '-e',
                        f'display dialog {json.dumps(popup_text, ensure_ascii=False)} with title {json.dumps(popup_title, ensure_ascii=False)} buttons {{"Open"}}'], env=env)
    else:
        subprocess.run(['zenity', '--info', '--title', popup_title, '--text', popup_text,
                        '--ok-label', 'Open', '--width', '480'], env=env)
    subprocess.run(['open' if sys.platform == 'darwin' else 'obsidian',
                    f'obsidian://open?vault=Obsidian%20Vault&file=Claude/{subdir.replace(" ", "%20")}/{fname}'],
                   env=env)

def recent_transcript(max_msgs=200):
    cutoff = (datetime.now() - timedelta(days=10)).timestamp()
    all_paths = sorted(Path.home().glob('.claude/transcripts/ses_*.jsonl'),
                       key=lambda p: p.stat().st_mtime, reverse=True)
    paths = [p for p in all_paths if p.stat().st_mtime >= cutoff] or all_paths[:20]
    messages = []
    for path in paths:
        with open(path) as f:
            for line in f:
                try:
                    obj = json.loads(line)
                    role = obj.get('type', '')
                    if role not in ('user', 'assistant'):
                        continue
                    content = obj.get('content', '')
                    if isinstance(content, list):
                        text = ' '.join(b.get('text', '') for b in content
                                        if isinstance(b, dict) and b.get('type') == 'text')
                    else:
                        text = str(content)
                    text = text.strip()
                    if text and len(text) > 10 and '[search-mode]' not in text:
                        messages.append(f"[{role}]: {text[:400]}")
                except Exception:
                    pass
    return '\n'.join(messages[:max_msgs])

def report(env):
    transcript = recent_transcript()
    if not transcript:
        print("No sessions this week.")
        return
    week = datetime.now().strftime('%Y-%m-%d')
    week_num = datetime.now().strftime('%Y-W%W')
    prompt = f"""Analyze this developer's week based on their Claude conversations.
Be honest, specific, encouraging. Not generic.

Return a markdown note formatted for Obsidian with wikilinks and frontmatter:

---
date: {week}
tags: [dev-report, weekly]
week: {week_num}
related: "[[lesson-{week_num}]]"
---

# Dev Report — {week}

## What you built this week
[specific projects/features]

## Bug patterns
[recurring errors — be honest]

## You're getting better at
[only if genuinely visible]

## Still struggling with
[honest gaps, no sugarcoating]

## One thing to focus on next week
[single most impactful improvement]

## Connected notes
- [[lesson-{week_num}]] — This week's learning focus
- [[Dev Reports]] — All reports

---
*Generated from Claude sessions — {week}*

TRANSCRIPTS:
{transcript}"""
    out = run_claude(prompt, env)
    if out:
        save_and_notify(out, 'Dev Reports', f'report-{week}',
                        f'Weekly Dev Report — {week}',
                        'Your report is ready!\n\nOpening in Obsidian...', env)

def learning(env):
    memory_dir = config.MEMORY_DIR
    def rd(n):
        p = memory_dir / n
        return p.read_text() if p.exists() else ''
    profile, workflows = rd('user_profile.md'), rd('project_workflows.md')
    lesson_log = memory_dir / 'learning_log.md'
    past = lesson_log.read_text() if lesson_log.exists() else 'None yet.'
    week = datetime.now().strftime('%Y-W%W')
    date = datetime.now().strftime('%Y-%m-%d')
    prompt = f"""You are a senior developer coaching a junior .NET/Blazor developer.
Pick ONE skill gap to focus on this week. Make it practical and immediately useful.

User profile:
{profile}

Common workflows:
{workflows}

Past lessons (don't repeat these):
{past}

Return a markdown note formatted for Obsidian with wikilinks and frontmatter:

---
date: {date}
tags: [learning, weekly]
week: {week}
topic: [topic name]
---

# This Week: [topic]

## Why this matters to you
[1-2 sentences, specific to their .NET/Blazor/Docker work]

## The one concept
[simple, no jargon, max 5 sentences]

## The one command or action to try today
```
[exact command]
```

## How you'll know it worked
[simple success criteria]

## Connected notes
- [[report-{date}]] — This week's dev report
- [[Learning Path]] — All lessons

---
*Generated by self-improve — {date}*

Keep it SHORT. One thing done well beats ten skimmed."""
    out = run_claude(prompt, env)
    if out:
        with open(lesson_log, 'a') as f:
            f.write(f"\n## {week}\n{out[:200]}\n")
        save_and_notify(out, 'Learning Path', f'lesson-{week}',
                        "This Week's Focus",
                        out[:600] + '\n\n(Full lesson saved to Obsidian → Learning Path)', env)

if __name__ == '__main__':
    mode = sys.argv[1] if len(sys.argv) > 1 else 'report'
    env = gui_env()
    {'report': report, 'learning': learning}.get(mode, report)(env)
