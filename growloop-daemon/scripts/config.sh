#!/usr/bin/env bash
# growloop shared config for shell scripts. Source, don't execute.
# Mirrors config.py — keep the two in sync.
: "${CLAUDE_CONFIG_DIR:=$HOME/.claude}"
: "${GROWLOOP_HOME:=$HOME/.growloop}"
: "${GROWLOOP_WORKSPACE:=$HOME/Desktop}"
: "${GROWLOOP_MODEL:=claude-haiku-4-5}"
: "${GROWLOOP_MODEL_HEAVY:=claude-sonnet-5}"
# cron runs with a minimal PATH — check the usual install locations too.
if [ -z "${CLAUDE_BIN:-}" ]; then
  CLAUDE_BIN="$(command -v claude || true)"
  for _c in "$HOME/.local/bin/claude" /usr/local/bin/claude /usr/bin/claude; do
    [ -n "$CLAUDE_BIN" ] && break
    [ -x "$_c" ] && CLAUDE_BIN="$_c"
  done
  : "${CLAUDE_BIN:=claude}"
fi

GROWLOOP_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -z "${GROWLOOP_MEMORY_DIR:-}" ]; then
  _slug="$(cd "$GROWLOOP_WORKSPACE" 2>/dev/null && pwd || echo "$GROWLOOP_WORKSPACE")"
  GROWLOOP_MEMORY_DIR="$CLAUDE_CONFIG_DIR/projects/${_slug//\//-}/memory"
fi
export CLAUDE_CONFIG_DIR GROWLOOP_HOME GROWLOOP_WORKSPACE GROWLOOP_MEMORY_DIR \
       GROWLOOP_MODEL GROWLOOP_MODEL_HEAVY CLAUDE_BIN GROWLOOP_SCRIPTS
