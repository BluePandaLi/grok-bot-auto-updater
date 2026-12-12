#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="com.xinli.grok-bot-auto-updater"
KEEPALIVE_LABEL="com.xinli.grok-bot-auto-updater-keepalive"
TRAY_LABEL="com.xinli.grok-bot-auto-updater-tray"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
KEEPALIVE_PLIST="$HOME/Library/LaunchAgents/${KEEPALIVE_LABEL}.plist"
TRAY_PLIST="$HOME/Library/LaunchAgents/${TRAY_LABEL}.plist"
APP_NAME="Grok Bot Updater.app"
STAGED_APP="$ROOT/$APP_NAME"
DEST_APP="/Applications/$APP_NAME"
BIN="$DEST_APP/Contents/MacOS/grok-bot-updater"
STATE_DIR="$HOME/Library/Application Support/grok-bot-auto-updater"
UID_NUM="$(id -u)"

chmod +x "$ROOT/install.sh" "$ROOT/uninstall.sh" "$ROOT/build.sh" "$ROOT/tray/build_app.sh" 2>/dev/null || true
mkdir -p "$HOME/Library/LaunchAgents"
mkdir -p "$HOME/Library/Logs/grok-bot-auto-updater"
mkdir -p "$STATE_DIR/tmp"

if [[ ! -w /Applications ]]; then
  echo "error: cannot write to /Applications (needed to install $APP_NAME)" >&2
  exit 1
fi

echo "Building app bundle…"
"$ROOT/tray/build_app.sh"

echo "Installing to ${DEST_APP}..."
pkill -f "Grok Bot Updater.app/Contents/MacOS/Grok Bot Updater" 2>/dev/null || true
sleep 0.3
rm -rf "$DEST_APP"
ditto "$STAGED_APP" "$DEST_APP"
xattr -dr com.apple.quarantine "$DEST_APP" 2>/dev/null || true
codesign --force --deep --sign - "$DEST_APP"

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
  <string>${STATE_DIR}</string>
  <key>ProcessType</key>
  <string>Background</string>
</dict>
</plist>
EOF

# Keepalive: relaunch Grok Bot if crashed or unresponsive.
cat > "$KEEPALIVE_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>${KEEPALIVE_LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${BIN}</string>
    <string>--ensure-running</string>
  </array>
  <key>StartInterval</key>
  <integer>60</integer>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${HOME}/Library/Logs/grok-bot-auto-updater/keepalive.out.log</string>
  <key>StandardErrorPath</key>
  <string>${HOME}/Library/Logs/grok-bot-auto-updater/keepalive.err.log</string>
  <key>WorkingDirectory</key>
  <string>${STATE_DIR}</string>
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
    <string>${DEST_APP}</string>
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
launchctl bootout "gui/${UID_NUM}/${KEEPALIVE_LABEL}" 2>/dev/null || true
launchctl bootout "gui/${UID_NUM}/${TRAY_LABEL}" 2>/dev/null || true
sleep 0.5

launchctl bootstrap "gui/${UID_NUM}" "$PLIST"
launchctl enable "gui/${UID_NUM}/${LABEL}" 2>/dev/null || true
launchctl bootstrap "gui/${UID_NUM}" "$KEEPALIVE_PLIST"
launchctl enable "gui/${UID_NUM}/${KEEPALIVE_LABEL}" 2>/dev/null || true
launchctl bootstrap "gui/${UID_NUM}" "$TRAY_PLIST"
launchctl enable "gui/${UID_NUM}/${TRAY_LABEL}" 2>/dev/null || true

open -a "$DEST_APP"
"$BIN" --status >/dev/null 2>&1 || true
"$BIN" --ensure-running >/dev/null 2>&1 || true

echo ""
echo "Installed:"
echo "  • App: /Applications/${APP_NAME}"
echo "  • LaunchAgent ${LABEL} (update every 30 minutes + at login)"
echo "  • LaunchAgent ${KEEPALIVE_LABEL} (keepalive every 60 seconds)"
echo "  • Tray LaunchAgent ${TRAY_LABEL} (at login)"
echo ""
echo "Look for GB↑ in the menu bar (overflow « if crowded; ⌘-drag to reorder)."
echo "Logs: ~/Library/Logs/grok-bot-auto-updater/"
echo "Manual run: \"${BIN}\" --verbose"
echo "Keepalive:   \"${BIN}\" --ensure-running"
