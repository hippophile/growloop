---
name: weekly-review
description: User asks for their weekly dev report ("dev report", "how was my week") or learning focus ("learning path", "what should I learn this week"). Replaces the retired dev-report and learning-path skills.
---
# Weekly Review

One script, two modes. Output lands in Obsidian (`Claude/Dev Reports`, `Claude/Learning Path`) plus a zenity popup.

```bash
python3 ~/.growloop/scripts/weekly-review.py report    # honest week-in-review from recent transcripts
python3 ~/.growloop/scripts/weekly-review.py learning  # ONE micro-lesson for the week, from memory gaps
```

Cron runs these directly (Monday 10:07 learning, Friday 16:13 report) — no claude wrapper.
The script itself shells out to `claude --model claude-haiku-4-5 --print` for the LLM step.
If it prints "No sessions this week." check `~/.claude/transcripts/ses_*.jsonl` still exists — the transcript location is a Claude Code internal and can move between versions.
