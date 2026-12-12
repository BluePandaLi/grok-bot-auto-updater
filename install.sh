#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="com.xinli.grok-bot-keeper"
KEEPALIVE_LABEL="com.xinli.grok-bot-keeper-keepalive"
TRAY_LABEL="com.xinli.grok-bot-keeper-tray"
# Legacy names from "Grok Bot Updater" / auto-updater installs
OLD_LABEL="com.xinli.grok-bot-auto-updater"
OLD_KEEPALIVE_LABEL="com.xinli.grok-bot-auto-updater-keepalive"
OLD_TRAY_LABEL="com.xinli.grok-bot-auto-updater-tray"
OLD_APP="/Applications/Grok Bot Updater.app"
OLD_STATE="$HOME/Library/Application Support/grok-bot-auto-updater"
OLD_LOGS="$HOME/Library/Logs/grok-bot-auto-updater"

PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
KEEPALIVE_PLIST="$HOME/Library/LaunchAgents/${KEEPALIVE_LABEL}.plist"
TRAY_PLIST="$HOME/Library/LaunchAgents/${TRAY_LABEL}.plist"
APP_NAME="Grok Bot Keeper.app"
STAGED_APP="$ROOT/$APP_NAME"
DEST_APP="/Applications/$APP_NAME"
BIN="$DEST_APP/Contents/MacOS/grok-bot-keeper"
STATE_DIR="$HOME/Library/Application Support/grok-bot-keeper"
LOG_DIR="$HOME/Library/Logs/grok-bot-keeper"
UID_NUM="$(id -u)"

chmod +x "$ROOT/install.sh" "$ROOT/uninstall.sh" "$ROOT/build.sh" "$ROOT/tray/build_app.sh" 2>/dev/null || true
mkdir -p "$HOME/Library/LaunchAgents"
mkdir -p "$LOG_DIR"
mkdir -p "$STATE_DIR/tmp"

if [[ ! -w /Applications ]]; then
  echo "error: cannot write to /Applications (needed to install $APP_NAME)" >&2
  exit 1
fi

# Stop legacy agents/apps from the previous product name.
for lbl in "$OLD_LABEL" "$OLD_KEEPALIVE_LABEL" "$OLD_TRAY_LABEL" "$LABEL" "$KEEPALIVE_LABEL" "$TRAY_LABEL"; do
  launchctl bootout "gui/${UID_NUM}/${lbl}" 2>/dev/null || true
done
pkill -f "Grok Bot Updater.app/Contents/MacOS/Grok Bot Updater" 2>/dev/null || true
pkill -f "Grok Bot Keeper.app/Contents/MacOS/Grok Bot Keeper" 2>/dev/null || true
rm -f \
  "$HOME/Library/LaunchAgents/${OLD_LABEL}.plist" \
  "$HOME/Library/LaunchAgents/${OLD_KEEPALIVE_LABEL}.plist" \
  "$HOME/Library/LaunchAgents/${OLD_TRAY_LABEL}.plist"
if [[ -d "$OLD_APP" ]]; then
  rm -rf "$OLD_APP"
  echo "Removed legacy ${OLD_APP}"
fi

# Migrate state/logs once if upgrading from the old product name.
if [[ -d "$OLD_STATE" && ! -e "$STATE_DIR/status.json" ]]; then
  echo "Migrating state from grok-bot-auto-updater…"
  rsync -a "$OLD_STATE/" "$STATE_DIR/" 2>/dev/null || cp -R "$OLD_STATE/." "$STATE_DIR/"
fi
if [[ -d "$OLD_LOGS" && ! -e "$LOG_DIR/keeper.log" ]]; then
  mkdir -p "$LOG_DIR"
  rsync -a "$OLD_LOGS/" "$LOG_DIR/" 2>/dev/null || cp -R "$OLD_LOGS/." "$LOG_DIR/"
  if [[ -f "$LOG_DIR/updater.log" && ! -f "$LOG_DIR/keeper.log" ]]; then
    mv "$LOG_DIR/updater.log" "$LOG_DIR/keeper.log"
  fi
fi

echo "Building app bundle…"
"$ROOT/tray/build_app.sh"

echo "Installing to ${DEST_APP}..."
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
  <string>${LOG_DIR}/launchd.out.log</string>
  <key>StandardErrorPath</key>
  <string>${LOG_DIR}/launchd.err.log</string>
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
  <string>${LOG_DIR}/keepalive.out.log</string>
  <key>StandardErrorPath</key>
  <string>${LOG_DIR}/keepalive.err.log</string>
  <key>WorkingDirectory</key>
  <string>${STATE_DIR}</string>
  <key>ProcessType</key>
  <string>Background</string>
</dict>
</plist>
EOF

# Menu bar tray at login.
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
  <string>${LOG_DIR}/tray.out.log</string>
  <key>StandardErrorPath</key>
  <string>${LOG_DIR}/tray.err.log</string>
</dict>
</plist>
EOF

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
echo "Look for GK↑ in the menu bar (overflow « if crowded; ⌘-drag to reorder)."
echo "Logs: ~/Library/Logs/grok-bot-keeper/"
echo "Manual run: \"${BIN}\" --verbose"
echo "Keepalive:   \"${BIN}\" --ensure-running"
