#!/bin/bash
set -euo pipefail

LABEL="com.xinli.grok-bot-keeper"
KEEPALIVE_LABEL="com.xinli.grok-bot-keeper-keepalive"
TRAY_LABEL="com.xinli.grok-bot-keeper-tray"
OLD_LABEL="com.xinli.grok-bot-auto-updater"
OLD_KEEPALIVE_LABEL="com.xinli.grok-bot-auto-updater-keepalive"
OLD_TRAY_LABEL="com.xinli.grok-bot-auto-updater-tray"

DEST_APP="/Applications/Grok Bot Keeper.app"
OLD_APP="/Applications/Grok Bot Updater.app"
UID_NUM="$(id -u)"

for lbl in "$LABEL" "$KEEPALIVE_LABEL" "$TRAY_LABEL" "$OLD_LABEL" "$OLD_KEEPALIVE_LABEL" "$OLD_TRAY_LABEL"; do
  launchctl bootout "gui/${UID_NUM}/${lbl}" 2>/dev/null || true
  rm -f "$HOME/Library/LaunchAgents/${lbl}.plist"
done

pkill -f "Grok Bot Keeper.app/Contents/MacOS/Grok Bot Keeper" 2>/dev/null || true
pkill -f "Grok Bot Updater.app/Contents/MacOS/Grok Bot Updater" 2>/dev/null || true

for app in "$DEST_APP" "$OLD_APP"; do
  if [[ -d "$app" ]]; then
    rm -rf "$app"
    echo "Removed ${app}"
  fi
done

echo "Removed LaunchAgents (current and legacy names)."
echo "Menu bar icon should disappear."
echo "State and logs were left in place. Delete for a full cleanup:"
echo "  ~/Library/Application Support/grok-bot-keeper"
echo "  ~/Library/Logs/grok-bot-keeper"
echo "  ~/Library/Application Support/grok-bot-auto-updater   # legacy"
echo "  ~/Library/Logs/grok-bot-auto-updater                 # legacy"
