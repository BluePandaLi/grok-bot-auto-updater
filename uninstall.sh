#!/bin/bash
set -euo pipefail

LABEL="com.xinli.grok-bot-auto-updater"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"

launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
rm -f "$PLIST"
echo "Removed LaunchAgent ${LABEL}."
echo "Source and backups were left in place. Delete ~/grok-bot-auto-updater and"
echo "~/Library/Application Support/grok-bot-auto-updater if you want a full cleanup."
