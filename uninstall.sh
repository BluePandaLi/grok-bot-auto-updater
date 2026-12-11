#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="com.xinli.grok-bot-auto-updater"
TRAY_LABEL="com.xinli.grok-bot-auto-updater-tray"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
TRAY_PLIST="$HOME/Library/LaunchAgents/${TRAY_LABEL}.plist"
UID_NUM="$(id -u)"

launchctl bootout "gui/${UID_NUM}/${LABEL}" 2>/dev/null || true
launchctl bootout "gui/${UID_NUM}/${TRAY_LABEL}" 2>/dev/null || true
pkill -f "Grok Bot Updater.app/Contents/MacOS/Grok Bot Updater" 2>/dev/null || true
rm -f "$PLIST" "$TRAY_PLIST"

echo "Removed LaunchAgents ${LABEL} and ${TRAY_LABEL}."
echo "Menu bar icon should disappear."
echo "Source, built app, and backups were left in place."
echo "Delete these for a full cleanup:"
echo "  ${ROOT}"
echo "  ~/Library/Application Support/grok-bot-auto-updater"
echo "  ~/Library/Logs/grok-bot-auto-updater"
