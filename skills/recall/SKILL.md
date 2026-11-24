---
name: recall
description: User asks "what do we know about X", "recall X", "search memory for X", "have we dealt with X before", or Claude needs facts from another project's memory that isn't loaded in this session.
---
# Recall: targeted memory retrieval

Search the growloop FTS5 index (all project memory tiers + git archive):

```bash
python3 ~/.growloop/scripts/build-index.py search "<query>"
```

- Query syntax is SQLite FTS5: bare words are ANDed; use `OR`, quotes for phrases.
- Output lines: `[memory/<type>] <project>/<file>: <snippet>` and `[git/<project>] <message> (<date>)`.
- A hit names a memory file — read the full file at `~/.claude/projects/<project-slug>/memory/<file>.md` before relying on details; snippets truncate.
- Index is rebuilt by the weekly self-improve run. If results look stale, rebuild first: `python3 ~/.growloop/scripts/build-index.py`
- No hits ≠ no knowledge — try a synonym before concluding memory has nothing.
