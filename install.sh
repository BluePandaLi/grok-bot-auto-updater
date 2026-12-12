#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="com.xinli.grok-bot-auto-updater"
TRAY_LABEL="com.xinli.grok-bot-auto-updater-tray"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
TRAY_PLIST="$HOME/Library/LaunchAgents/${TRAY_LABEL}.plist"
BIN="$ROOT/grok-bot-updater"
APP="$ROOT/Grok Bot Updater.app"
UID_NUM="$(id -u)"

chmod +x "$ROOT/install.sh" "$ROOT/uninstall.sh" "$ROOT/build.sh" "$ROOT/tray/build_app.sh" 2>/dev/null || true
mkdir -p "$HOME/Library/LaunchAgents"
mkdir -p "$HOME/Library/Logs/grok-bot-auto-updater"
mkdir -p "$HOME/Library/Application Support/grok-bot-auto-updater/tmp"

# Remember install root for the tray app (also resolves via sibling path).
cat > "$HOME/Library/Application Support/grok-bot-auto-updater/tray-config.json" <<EOF
{
  "root": "${ROOT}"
}
EOF

echo "Building Swift updater CLI…"
"$ROOT/build.sh"

echo "Building menu bar app…"
"$ROOT/tray/build_app.sh"

# Periodic updater. Shared lock + pause flag with the tray.
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${BIN}</string>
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

# Menu bar tray at login. No KeepAlive: "退出菜单栏" stays quit until next login or manual open.
cat > "$TRAY_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${TRAY_LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/open</string>
    <string>-a</string>
    <string>${APP}</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${HOME}/Library/Logs/grok-bot-auto-updater/tray.out.log</string>
  <key>StandardErrorPath</key>
  <string>${HOME}/Library/Logs/grok-bot-auto-updater/tray.err.log</string>
</dict>
</plist>
EOF

launchctl bootout "gui/${UID_NUM}/${LABEL}" 2>/dev/null || true
launchctl bootout "gui/${UID_NUM}/${TRAY_LABEL}" 2>/dev/null || true
pkill -f "Grok Bot Updater.app/Contents/MacOS/Grok Bot Updater" 2>/dev/null || true
sleep 0.5

launchctl bootstrap "gui/${UID_NUM}" "$PLIST"
launchctl enable "gui/${UID_NUM}/${LABEL}" 2>/dev/null || true
launchctl bootstrap "gui/${UID_NUM}" "$TRAY_PLIST"
launchctl enable "gui/${UID_NUM}/${TRAY_LABEL}" 2>/dev/null || true

open -a "$APP"
"$BIN" --status >/dev/null 2>&1 || true

echo ""
echo "Installed:"
echo "  • LaunchAgent ${LABEL} (every 30 minutes + at login)"
echo "  • Menu bar app: ${APP}"
echo "  • Tray LaunchAgent ${TRAY_LABEL} (at login)"
echo ""
echo "Look for GB↑ in the menu bar (overflow « if crowded; ⌘-drag to reorder)."
echo "Logs: ~/Library/Logs/grok-bot-auto-updater/"
echo "Manual run: \"$BIN\" --verbose"
