#!/bin/bash
set -euo pipefail

LABEL="com.xinli.grok-bot-auto-updater"
KEEPALIVE_LABEL="com.xinli.grok-bot-auto-updater-keepalive"
TRAY_LABEL="com.xinli.grok-bot-auto-updater-tray"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
KEEPALIVE_PLIST="$HOME/Library/LaunchAgents/${KEEPALIVE_LABEL}.plist"
TRAY_PLIST="$HOME/Library/LaunchAgents/${TRAY_LABEL}.plist"
DEST_APP="/Applications/Grok Bot Updater.app"
UID_NUM="$(id -u)"

launchctl bootout "gui/${UID_NUM}/${LABEL}" 2>/dev/null || true
launchctl bootout "gui/${UID_NUM}/${KEEPALIVE_LABEL}" 2>/dev/null || true
launchctl bootout "gui/${UID_NUM}/${TRAY_LABEL}" 2>/dev/null || true
pkill -f "Grok Bot Updater.app/Contents/MacOS/Grok Bot Updater" 2>/dev/null || true
rm -f "$PLIST" "$KEEPALIVE_PLIST" "$TRAY_PLIST"

if [[ -d "$DEST_APP" ]]; then
  rm -rf "$DEST_APP"
  echo "Removed ${DEST_APP}"
else
  echo "App not found at ${DEST_APP} (already removed?)"
fi

echo "Removed LaunchAgents ${LABEL}, ${KEEPALIVE_LABEL}, and ${TRAY_LABEL}."
echo "Menu bar icon should disappear."
echo "State and logs were left in place. Delete for a full cleanup:"
echo "  ~/Library/Application Support/grok-bot-auto-updater"
echo "  ~/Library/Logs/grok-bot-auto-updater"
