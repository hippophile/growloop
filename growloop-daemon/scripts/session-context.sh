#!/bin/bash
# growloop session-context hook (SessionStart): targeted retrieval, Unblocked-style.
# Injects: FTS memory hits for this project (only when the harness won't load a
# memory dir for this cwd), active openspec changes, and recent git commits.
# Everything it prints becomes session context. Fail quiet — never block startup.
input=$(cat 2>/dev/null)
cwd=$(printf '%s' "$input" | python3 -c "import sys,json;print(json.load(sys.stdin).get('cwd',''))" 2>/dev/null)
[ -z "$cwd" ] && cwd="$PWD"
cd "$cwd" 2>/dev/null || exit 0
root=$(git rev-parse --show-toplevel 2>/dev/null)
[ -z "$root" ] && root="$cwd"
proj=$(basename "$root")

emitted=0
header() { [ "$emitted" = 0 ] && echo "## growloop session context ($proj)" && emitted=1; }

# 1. Memory retrieval — only when this cwd's own memory dir won't be auto-loaded
slug=$(printf '%s' "$cwd" | sed 's|[/._]|-|g')
if [ ! -f "$HOME/.claude/projects/$slug/memory/MEMORY.md" ]; then
  hits=$(python3 "$HOME/.growloop/scripts/build-index.py" search "$proj" 2>/dev/null | head -6)
  if [ -n "$hits" ]; then
    header
    echo "Relevant memories (FTS match on '$proj'; verify before relying on them):"
    printf '%s\n' "$hits"
  fi
fi

# 2. Active openspec changes
if [ -d "$root/openspec/changes" ]; then
  ch=$(ls "$root/openspec/changes" 2>/dev/null | grep -v '^archive$' | head -5)
  if [ -n "$ch" ]; then
    header
    echo "Active openspec changes: $(printf '%s' "$ch" | tr '\n' ' ')"
  fi
fi

# 3. Recent commits
log=$(git -C "$root" log --oneline -5 2>/dev/null)
if [ -n "$log" ]; then
  header
  echo "Recent commits:"
  printf '%s\n' "$log"
fi
exit 0
