#!/bin/bash
set -e

echo ""
echo "╔══════════════════════════════════════╗"
echo "║         growloop installer           ║"
echo "║  your AI dev brain, on autopilot     ║"
echo "╚══════════════════════════════════════╝"
echo ""

# ── Check dependencies ────────────────────────────────────────────────────────

if ! command -v claude &>/dev/null; then
    echo "✗ Claude Code CLI not found. Install from: https://claude.ai/code"
    exit 1
fi

CLAUDE_BIN=$(which claude)
echo "✓ Claude found: $CLAUDE_BIN"

if ! command -v python3 &>/dev/null; then
    echo "✗ python3 required. Install with: sudo apt install python3"
    exit 1
fi
echo "✓ python3 found"

if [ "$(uname)" != "Darwin" ] && ! command -v zenity &>/dev/null; then
    echo "⚠  zenity not found — desktop popups won't work."
    echo "   Install with: sudo apt install zenity"
    echo "   (optional — everything else will still work)"
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── Skills ─────────────────────────────────────────────────────────────────────

SKILLS_DIR="$HOME/.claude/skills"
mkdir -p "$SKILLS_DIR"

echo ""
echo "Installing skills..."

for skill in "$REPO_DIR"/skills/*/; do
    skill_name=$(basename "$skill")
    dest="$SKILLS_DIR/$skill_name"
    mkdir -p "$dest"
    cp -r "$skill"* "$dest/"
    echo "  ✓ $skill_name"
done

echo ""

# ── growloop daemon (self-improve engine: scripts + git hooks) ────────────────

echo ""
echo "Installing growloop daemon..."

GROWLOOP_HOME="$HOME/.growloop"
mkdir -p "$GROWLOOP_HOME/scripts" "$GROWLOOP_HOME/hooks"
cp "$REPO_DIR"/growloop-daemon/scripts/* "$GROWLOOP_HOME/scripts/"
cp "$REPO_DIR"/growloop-daemon/hooks/* "$GROWLOOP_HOME/hooks/"
chmod +x "$GROWLOOP_HOME"/scripts/*.sh "$GROWLOOP_HOME"/hooks/* 2>/dev/null || true
echo "  ✓ scripts + git hooks → $GROWLOOP_HOME"
echo "  (hooks activate per-repo: copy $GROWLOOP_HOME/hooks/* into a repo's .git/hooks/ to use them there)"

# ── Agents, hooks, statusline ────────────────────────────────────────────────

echo ""
echo "Installing agents, hooks, statusline..."
mkdir -p "$HOME/.claude/agents" "$HOME/.claude/hooks"
cp "$REPO_DIR"/claude-config/agents/*.md "$HOME/.claude/agents/"
cp "$REPO_DIR"/claude-config/hooks/* "$HOME/.claude/hooks/"
cp "$REPO_DIR"/claude-config/statusline-command.sh "$HOME/.claude/statusline-command.sh"
chmod +x "$HOME"/.claude/hooks/* "$HOME/.claude/statusline-command.sh"
echo "  ✓ $(ls "$REPO_DIR"/claude-config/agents | wc -l) agents, $(ls "$REPO_DIR"/claude-config/hooks | wc -l) hooks, statusline"

# ── CLAUDE.md ──────────────────────────────────────────────────────────────────

echo ""
if [ -f "$HOME/.claude/CLAUDE.md" ]; then
    echo "⚠  ~/.claude/CLAUDE.md already exists — not overwriting."
    echo "   Reference copy: $REPO_DIR/claude-config/CLAUDE.md"
    echo "   Diff and merge manually if you want the growloop rules."
else
    cp "$REPO_DIR/claude-config/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
    echo "  ✓ CLAUDE.md installed"
fi

# ── settings.json ────────────────────────────────────────────────────────────

echo ""
echo "Merging settings.json..."
sed "s|__HOME__|$HOME|g" "$REPO_DIR/claude-config/settings.template.json" > /tmp/growloop_settings_template.$$.json

python3 - "$HOME/.claude/settings.json" /tmp/growloop_settings_template.$$.json << 'PYEOF'
import json, sys, os

target_path, template_path = sys.argv[1], sys.argv[2]
template = json.load(open(template_path))

if os.path.exists(target_path):
    existing = json.load(open(target_path))
else:
    existing = {}

def merge(a, b):
    """Merge b into a. Lists get de-duped concatenation; dicts recurse; scalars from b win."""
    for k, v in b.items():
        if k in a and isinstance(a[k], dict) and isinstance(v, dict):
            merge(a[k], v)
        elif k in a and isinstance(a[k], list) and isinstance(v, list):
            a[k] = a[k] + [x for x in v if x not in a[k]]
        else:
            a[k] = v
    return a

merged = merge(existing, template)
json.dump(merged, open(target_path, "w"), indent=2)
print(f"  ✓ merged into {target_path}")
PYEOF

rm -f /tmp/growloop_settings_template.$$.json

# ── Plugins ───────────────────────────────────────────────────────────────────

echo ""
echo "Installing plugins..."

python3 - "$REPO_DIR/claude-config/plugins.json" << 'PYEOF'
import json, subprocess, sys

data = json.load(open(sys.argv[1]))

for mp in data["marketplaces"]:
    print(f"  → marketplace: {mp['name']}")
    subprocess.run(["claude", "plugin", "marketplace", "add", mp["repo"]], check=False)

for plugin in data["plugins"]:
    print(f"  → plugin: {plugin}")
    subprocess.run(["claude", "plugin", "install", plugin], check=False)
PYEOF

# ── Obsidian vault (optional) ────────────────────────────────────────────────

echo ""
VAULT_INPUT="${OBSIDIAN_VAULT:-}"
if [ -z "$VAULT_INPUT" ] && [ -t 0 ]; then read -rp "Obsidian vault path (leave blank to skip): " VAULT_INPUT; fi
if [ -n "$VAULT_INPUT" ]; then
    VAULT_PATH="${VAULT_INPUT/#\~/$HOME}"
    if [ -d "$VAULT_PATH" ]; then
        mkdir -p "$VAULT_PATH/Claude/Dev Reports"
        mkdir -p "$VAULT_PATH/Claude/Learning Path"
        cp "$REPO_DIR/obsidian/Dev Reports.md" "$VAULT_PATH/Claude/Dev Reports.md"
        cp "$REPO_DIR/obsidian/Learning Path.md" "$VAULT_PATH/Claude/Learning Path.md"
        echo "  ✓ Claude/ folder created in vault"
    else
        echo "  ✗ Directory not found, skipping Obsidian setup: $VAULT_PATH"
        VAULT_PATH=""
    fi
else
    echo "  Skipped."
    VAULT_PATH=""
fi

# ── Cron jobs ─────────────────────────────────────────────────────────────────

if [ "$(uname)" = "Darwin" ]; then
echo ""
echo "Setting up launchd jobs (macOS)..."
LA_DIR="$HOME/Library/LaunchAgents"
mkdir -p "$LA_DIR"
# label | weekday (empty = every day) | hour | command
make_job() {
    local label="$1" weekday="$2" hour="$3" cmd="$4" plist="$LA_DIR/$1.plist" wd=""
    [ -n "$weekday" ] && wd="<key>Weekday</key><integer>$weekday</integer>"
    cat > "$plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>-lc</string><string>$cmd</string></array>
  <key>StartCalendarInterval</key><dict>$wd<key>Hour</key><integer>$hour</integer><key>Minute</key><integer>0</integer></dict>
  <key>WorkingDirectory</key><string>$HOME</string>
</dict></plist>
PLIST
    launchctl unload "$plist" 2>/dev/null || true
    launchctl load "$plist"
}
make_job com.growloop.self-improve "" 10 "cd \$HOME && $GROWLOOP_HOME/scripts/cron-run.sh /self-improve $HOME/.claude/self-improve.log"
make_job com.growloop.dev-report 5 16 "cd \$HOME && python3 $GROWLOOP_HOME/scripts/weekly-review.py report >> $HOME/.claude/dev-report.log 2>&1"
make_job com.growloop.learning-path 1 10 "cd \$HOME && python3 $GROWLOOP_HOME/scripts/weekly-review.py learning >> $HOME/.claude/learning-path.log 2>&1"
echo "  ✓ Daily 10am: self-improve"
echo "  ✓ Monday 10am: learning path"
echo "  ✓ Friday 4pm: dev report"
echo "  (remove with: launchctl unload ~/Library/LaunchAgents/com.growloop.*.plist)"
else
echo ""
echo "Setting up cron jobs..."

crontab -l 2>/dev/null | grep -v 'growloop\|self-improve\|weekly-review\|dev-report\|learning-path' > /tmp/growloop_cron_clean.$$.txt || true

cat >> /tmp/growloop_cron_clean.$$.txt << EOF
# growloop — self-improving dev brain
# Model + paths resolve from growloop-daemon/scripts/config.sh (override via env).
# cd \$HOME first: headless runs started in an untrusted workspace ignore the
# settings.json allowlist and hang on a permission prompt.
0 10 * * * cd \$HOME && $GROWLOOP_HOME/scripts/cron-run.sh "/self-improve" $HOME/.claude/self-improve.log
0 16 * * 5 cd \$HOME && python3 $GROWLOOP_HOME/scripts/weekly-review.py report >> $HOME/.claude/dev-report.log 2>&1
0 10 * * 1 cd \$HOME && python3 $GROWLOOP_HOME/scripts/weekly-review.py learning >> $HOME/.claude/learning-path.log 2>&1
EOF

crontab /tmp/growloop_cron_clean.$$.txt
rm /tmp/growloop_cron_clean.$$.txt
echo "  ✓ Daily 10am: self-improve"
echo "  ✓ Monday 10am: learning path"
echo "  ✓ Friday 4pm: dev report"
fi

# ── Done ──────────────────────────────────────────────────────────────────────

echo ""
echo "╔══════════════════════════════════════╗"
echo "║           growloop ready ✓           ║"
echo "╚══════════════════════════════════════╝"
echo ""
echo "$(ls "$REPO_DIR"/skills | wc -l) skills installed. Highlights:"
echo "  /self-improve  — run anytime to learn from your sessions"
echo "  /skill-writer  — write new skills with best practices"
echo "  /weekly-review — weekly dev report + learning focus"
echo ""
echo "Crons active — machine must be on at scheduled times."
echo "Check logs: cat ~/.claude/self-improve.log"
echo ""
echo "Star the repo if this helped you: https://github.com/Hippophile/growloop"
