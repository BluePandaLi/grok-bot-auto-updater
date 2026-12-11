#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="com.xinli.grok-bot-auto-updater"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
PY="$ROOT/grok_bot_updater.py"

chmod +x "$PY" "$ROOT/install.sh" "$ROOT/uninstall.sh" 2>/dev/null || true
mkdir -p "$HOME/Library/LaunchAgents"
mkdir -p "$HOME/Library/Logs/grok-bot-auto-updater"
mkdir -p "$HOME/Library/Application Support/grok-bot-auto-updater/tmp"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/python3</string>
    <string>${PY}</string>
  </array>
  <key>StartInterval</key>
  <integer>1800</integer>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${HOME}/Library/Logs/grok-bot-auto-updater/launchd.out.log</string>
  <key>StandardErrorPath</key>
  <string>${HOME}/Library/Logs/grok-bot-auto-updater/launchd.err.log</string>
  <key>WorkingDirectory</key>
  <string>${ROOT}</string>
  <key>ProcessType</key>
  <string>Background</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
launchctl enable "gui/$(id -u)/${LABEL}" 2>/dev/null || true
echo "Installed LaunchAgent ${LABEL} (every 30 minutes + at login)."
echo "Logs: ~/Library/Logs/grok-bot-auto-updater/"
echo "Manual run: python3 \"$PY\" --verbose"
