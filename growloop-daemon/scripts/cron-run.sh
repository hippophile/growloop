#!/bin/bash
# growloop cron wrapper: run a headless skill and make failures visible.
# If /self-improve exits without writing today's ledger line, append a failure line
# so the ledger's own health check can see dead runs.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"
SKILL="$1"; LOG="$2"

# A dead run only shows up in the ledger, which nothing reads between runs.
# Surface it on the desktop instead. cron has no GUI env, so rebuild it.
notify_failure() {
  local rc="$1" log="$2"
  if [ "$(uname)" = "Darwin" ]; then
    osascript -e "display notification \"Exited rc=$rc without a ledger line. Log: $log\" with title \"growloop: $SKILL run failed\"" 2>/dev/null || true
    return 0
  fi
  command -v notify-send >/dev/null 2>&1 || return 0
  export DISPLAY="${DISPLAY:-:0}"
  if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    local pid
    pid=$(pgrep -u "$USER" gnome-session 2>/dev/null | head -1)
    if [ -n "$pid" ]; then
      export DBUS_SESSION_BUS_ADDRESS="$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null \
        | grep '^DBUS_SESSION_BUS_ADDRESS=' | cut -d= -f2-)"
    fi
  fi
  notify-send -u critical "growloop: $SKILL run failed" \
    "Exited rc=$rc without writing a ledger line.\nLog: $log" 2>/dev/null || true
}
"$CLAUDE_BIN" --model "$GROWLOOP_MODEL" --print "$SKILL" >> "$LOG" 2>&1
rc=$?
if [ "$SKILL" = "/self-improve" ]; then
  LEDGER="$CLAUDE_CONFIG_DIR/self-improve-state.jsonl"
  today=$(date +%F)
  if ! tail -1 "$LEDGER" 2>/dev/null | grep -q "\"date\":\"$today\""; then
    echo "{\"date\":\"$today\",\"new\":0,\"regressions\":0,\"retired\":0,\"wins\":0,\"files_changed\":[],\"asked\":null,\"quiet\":true,\"failed\":true,\"note\":\"cron run exited rc=$rc without writing ledger\"}" >> "$LEDGER"
    notify_failure "$rc" "$LOG"
  fi
fi
exit $rc
