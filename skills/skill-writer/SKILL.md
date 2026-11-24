---
name: skill-writer
description: User wants to create, write, or improve a Claude Code skill file (SKILL.md).
---
# How to Write Claude Code Skills

## File structure
Global skills: `~/.claude/skills/<name>/SKILL.md`
Project skills: `.claude/skills/<name>/SKILL.md`

## Required format
```yaml
---
name: slug-kebab-case        # matches folder name exactly
description: <trigger condition — see below>
---
# Instructions
...
```
SKILL.md has NO model field — model selection belongs to agents (`~/.claude/agents/*.md` frontmatter) and to explicit `claude --model ...` calls inside a skill's commands, never to skill frontmatter.

## The description field — critical
Always loaded in context. Claude reads it to decide whether to load the full skill.
Write it as a trigger condition with the user's actual phrasings, not a summary.
Length: as long as the trigger needs — the best skills here (analyze, critique, recall) use 30–50 words listing concrete trigger phrases. Short is only a virtue when the trigger is genuinely simple. Include DO-NOT-USE conditions when a sibling skill owns the neighboring territory.

| Bad | Good |
|-----|------|
| "A Python skill" | "User is writing, debugging, or refactoring Python code" |
| "Helps with UI" | "User says 'fix the UI', 'polish this page', or wants spacing/layout/contrast fixed" |
| "ALWAYS use for every response" | (not a trigger — always-on behavior belongs in CLAUDE.md or an output style, never a skill) |

## Instruction body rules
- Loaded on demand only (can be long — up to ~50K tokens)
- Put most critical rule FIRST
- Use `##` headers for sections
- List exact bash commands Claude should run
- Specify output format expected
- Never reference files/paths that only exist in one repo without naming the repo; never reference `/tmp` artifacts (they vanish)

## Progressive disclosure pattern (recommended)
```
description: [trigger condition]           ← always in context
# Instructions
## Core rules (3-5 bullets)               ← quick reference
## Detailed reference                     ← loaded when needed
## Examples                               ← optional
```

## Scheduled/autonomous skills
Scheduling is done by the OS crontab, not by any Claude tool. Pattern used by self-improve/weekly-review here:
1. Put the real logic in a script under `~/.growloop/scripts/` (allowlisted, cron-safe) — not a giant heredoc in the skill body.
2. Cron runs the script directly; the script shells out to `claude --model claude-haiku-4-5 --print "<prompt>"` for the LLM step (Haiku = cheapest).
3. Headless runs die on permission prompts: the cron working directory must be a TRUSTED workspace (`projects["<dir>"].hasTrustDialogAccepted: true` in `~/.claude.json`) and commands allowlisted in settings.
4. Failures must be visible: write a ledger/log line even on failure (see `cron-run.sh`).

## Checklist before saving
- [ ] `name` slug matches directory name
- [ ] `description` is a trigger condition with real user phrasings (+ DO-NOT-USE boundary if a sibling skill overlaps)
- [ ] First instruction is the most important rule
- [ ] No references to tools/files that don't exist; repo-specific paths name the repo
- [ ] Doesn't contradict an existing skill's scope (check the skill list first)
- [ ] If scheduled: logic in a script, crontab line documented in the skill, failure visible in a log/ledger
