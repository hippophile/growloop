#!/usr/bin/env bash
# Stop hook: a turn may not end with a broken .NET build.
# Runs only when .cs/.razor/.csproj files changed; builds every non-test csproj (or the .sln if one exists).
input=$(cat)
# avoid infinite loop: if we already blocked once this turn, let it stop
echo "$input" | grep -q '"stop_hook_active":true' && exit 0
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
changed=$( { git diff --name-only HEAD; git ls-files --others --exclude-standard; } 2>/dev/null | grep -E '\.(cs|razor|csproj)$' )
[ -z "$changed" ] && exit 0
targets=$(ls *.sln 2>/dev/null)
[ -z "$targets" ] && targets=$(find . -name '*.csproj' -not -path '*/bin/*' -not -path '*/obj/*' -not -path '*/tests/*' -not -path '*/node_modules/*')
[ -z "$targets" ] && exit 0
TO=$(command -v timeout || command -v gtimeout || true)
out=""
for t in $targets; do
  out+=$(${TO:+$TO 240} dotnet build "$t" --nologo -v q 2>&1 | grep -E "error |Build FAILED" | head -10)
done
if [ -n "$out" ]; then
  printf '%s' "$out" | python3 -c 'import json,sys;print(json.dumps({"decision":"block","reason":"dotnet build FAILED. Fix before stopping:\n"+sys.stdin.read()}))'
fi
exit 0
