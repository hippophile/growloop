#!/usr/bin/env bash
# growloop analysis — delta-aware pattern extraction. See self-improve SKILL.md Step 2.
# Prints the model's JSON verdict to stdout.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"

{
  echo "=== CURRENT MEMORY (do NOT re-report anything already here) ==="
  cat "$GROWLOOP_MEMORY_DIR/MEMORY.md" 2>/dev/null
  cat "$CLAUDE_CONFIG_DIR"/projects/*/memory/MEMORY.md 2>/dev/null | head -120
  echo "=== TRANSCRIPT EXCERPTS ==="
  python3 "$GROWLOOP_SCRIPTS/extract-transcripts.py"
} | "$CLAUDE_BIN" --model "$GROWLOOP_MODEL_HEAVY" --print \
'Analyze these Claude Code conversation excerpts against the CURRENT MEMORY above.
Be RUTHLESS. Only report what is NEW or what CONTRADICTS existing memory.
Empty arrays are fine — better empty than padded.

Return ONLY valid JSON (no markdown):
{
  "corrections": ["explicit user corrections (no/wrong/stop/dont) NOT already in memory"],
  "regressions": ["corrections that ARE in memory but the user had to repeat anyway — name the memory that failed"],
  "wins": ["things the user explicitly praised or accepted first-try that are not yet captured as a pattern"],
  "preferences": ["non-obvious NEW style/workflow preferences"],
  "stale_candidates": ["memory entries the excerpts contradict or that never seemed relevant"],
  "contradictions": ["pairs of existing rules/memories that conflict with each other"],
  "common_tasks": ["NEW workflows that appeared multiple times"],
  "clarify": ["at most ONE question worth asking the user — only if transcripts genuinely cannot answer it"],
  "suggested_skills": [{"name": "...", "description": "...", "reason": "..."}],
  "per_project": {"<project-slug>": ["insights specific to that project only"]}
}
If unsure whether something belongs: leave it out.'
