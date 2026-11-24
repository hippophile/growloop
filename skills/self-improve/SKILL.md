---
name: self-improve
description: User says "self-improve", "learn from my convos", "update yourself", or wants Claude to extract patterns from past sessions and update memory/skills.
---
# Self-Improve: Learn From Sessions, Verify It Worked

## Principle
This is a learning loop, not a note-taker. Every run must answer four questions:
1. What NEW signal appeared? (delta vs. existing memory — never re-discover known facts)
2. Did past memories WORK? (a correction recurring after it was memorized = the memory failed)
3. What should be FORGOTTEN? (stale memories are worse than none)
4. What worked WELL? (reinforce wins, not only constraints)

## Step 1 — Extract transcripts (contained script, cron-safe)

```bash
python3 $HOME/.growloop/scripts/extract-transcripts.py
```

The script (not inline python — it's allowlisted in settings.json so headless cron runs never
die on a permission prompt) reads the newest 15 sessions from `~/.claude/projects/*/*.jsonl`,
grouped by PROJECT, and guards against the known failure modes:
- skips sidechain (subagent) transcripts
- **skips self-improve sessions entirely** — the loop must never re-learn its own conclusions
- takes the TAIL of each session (recent corrections), not the head
- user messages primary (400 chars), assistant capped at 150 — patterns come from the user

## Step 2 — Analyze (delta-aware)

```bash
bash $HOME/.growloop/scripts/analyze.sh
```

One allowlisted script, cron-safe. It concatenates (a) all current MEMORY.md indexes, (b) the
transcript excerpts from Step 1, and pipes them to `claude --model claude-sonnet-4-5 --print`
with the delta-aware instruction. Feeding current memory in is what makes the run cheap — the
model reports ONLY what is new, what contradicts memory, or what regressed. It returns JSON:
`corrections`, `regressions` (corrections already in memory the user had to repeat — the memory
FAILED), `wins`, `preferences`, `stale_candidates`, `contradictions`, `common_tasks`, `clarify`
(max one question), `suggested_skills`, `per_project` (project-scoped insights, keyed by slug).
Edit the prompt inside `analyze.sh`, not here — the script is the single source of truth.

## Step 3 — Route updates to the RIGHT memory dir

Memory is per-project. Writing everything into one dir means most sessions never load it.

| Insight scope | Destination |
|---|---|
| Global (communication style, user profile, cross-project workflow) | `~/.claude/projects/<your-home-project>/memory/` (the tier that feeds global CLAUDE.md) |
| Project-specific (from `per_project`) | that project's own dir: `~/.claude/projects/<project-slug>/memory/` — create `MEMORY.md` index line + memory file there |

Rules (unchanged): overwrite, never append; max 30 lines/file; max 15 index entries; read → merge
→ dedupe → rewrite. File format:
```markdown
---
name: slug
description: one-line summary
metadata:
  type: feedback|user|project|reference
  last-confirmed: YYYY-MM-DD
---
[Content. For feedback: rule first, then **Why:** and **How to apply:** lines.]
```

**Regressions get priority over everything else.** A failed memory is not fixed by adding a
second memory saying the same thing louder — REWRITE the failing one: sharper trigger phrase,
concrete example of the violation, move it higher in MEMORY.md. Log the regression in the ledger.

**Wins** become positive patterns ("when X, do Y — user approved this") in the same feedback
files. A confirmed good behavior steers better than three prohibitions.

**Contradictions**: don't resolve silently. Either queue the one `clarify` question, or pick the
stricter rule and note the conflict inside the memory file so the next run re-checks it.

## Step 4 — Decay pass (forgetting is a feature)

For every memory file touched or read this run, stamp `last-confirmed:` with today when the
excerpts confirmed it still holds. Then:
- `last-confirmed` older than **60 days** AND never referenced in recent sessions → move to
  `~/.growloop/archive/memory-retired/` (don't delete — retire).
- Anything in `stale_candidates` → verify against the transcripts; retire or rewrite.

Compaction (unchanged): any file over 40 lines → compress with
`claude --model claude-haiku-4-5 --print` preserving frontmatter; index over 15 entries → keep
the entries that most change behavior.

## Step 5 — Clarify + skill popups (max one question per run)

Needs GUI env from cron — ALWAYS set both, for every zenity call in this skill:
```bash
export DISPLAY=${DISPLAY:-:0}
export DBUS_SESSION_BUS_ADDRESS=${DBUS_SESSION_BUS_ADDRESS:-$(cat /proc/$(pgrep -u $USER gnome-session | head -1)/environ 2>/dev/null | tr '\0' '\n' | grep DBUS_SESSION_BUS_ADDRESS | cut -d= -f2-)}
```

- If `clarify` is non-empty: ONE `zenity --entry` question. Answer → memory; dismissed → drop it
  (never re-ask the same question twice; note it in the ledger).
- For each `suggested_skills` entry (and any friction topic at 3+ occurrences): the existing
  flow — `zenity --question` (Yes/Skip) → optional notes entry → generate SKILL.md with
  `claude --model claude-haiku-4-5 --print` following `~/.claude/skills/skill-writer/SKILL.md`
  rules → write to `~/.claude/skills/<name>/SKILL.md` → confirmation popup.

## Step 6 — Ledger (the system measures itself)

Append ONE line to `~/.claude/self-improve-state.jsonl` every run, even quiet ones — via the
allowlisted script, NOT a shell `>>` redirect (a bare redirect into `~/.claude` is denied in
headless cron runs, which is what silently killed the 08-24 and 09-07 runs):
```bash
python3 $HOME/.growloop/scripts/ledger-append.py '{"new":N,"regressions":N,"retired":N,"wins":N,"files_changed":["..."],"asked":"question or null","quiet":true|false}'
```
It stamps today's `date` and writes compact JSON, which is the form `cron-run.sh` greps for.

Read the last 4 entries at the START of each run:
- 3+ consecutive quiet runs → say so and recommend widening the cadence.
- The same regression twice → the rewrite didn't work either; escalate to a clarify question.
This ledger is the only place "is this loop worth running?" can be answered from.

## Step 7 — Rebuild index + regenerate global CLAUDE.md

```bash
python3 $HOME/.growloop/scripts/build-index.py     # FTS5 over ALL project memory dirs + git archive
python3 $HOME/.growloop/scripts/inject-context.py  # global tier → ~/.claude/CLAUDE.md
```
Search anytime: `python3 ~/.growloop/scripts/build-index.py search "docker volumes"`

## Schedule

Weekly, Monday 10:03 — the installed crontab and this doc MUST agree:
```
3 10 * * 1  $HOME/.growloop/scripts/cron-run.sh "/self-improve" $HOME/.claude/self-improve.log
```
`cron-run.sh` wraps the claude call and, if the run dies without writing today's ledger
line, appends a `"failed":true` line — dead runs are visible to the Step 6 health check.
(Root cause of the Aug 2026 dead runs: `$HOME` was an untrusted workspace, so headless
runs ignored the settings.local.json allowlist and hung on permission prompts. Fixed by
setting `projects["$HOME"].hasTrustDialogAccepted: true` in `~/.claude.json`.)
Daily was tried and produced mostly quiet runs; the ledger justifies any future cadence change.

## Cost
Claude Pro/Max subscription: $0.00 per run — usage included in plan.
API key (pay-as-you-go): ~$0.03–0.05 per run.

## Silent mode (for cron)
When invoked via schedule or with `--silent`:
- No user-facing explanations; write updates directly
- Popups (clarify/skills) still allowed — they are the user-facing channel
- Output only: ledger line + list of files changed
