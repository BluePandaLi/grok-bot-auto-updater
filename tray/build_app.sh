#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TRAY="$ROOT/tray"
APP="$ROOT/Grok Bot Updater.app"
MACOS="$APP/Contents/MacOS"
RES="$APP/Contents/Resources"
ICON_BIN="$TRAY/.generate_icon"
CLI_STAGING="$ROOT/grok-bot-updater"

echo "Building updater CLI…"
"$ROOT/build.sh"

echo "Generating icons…"
/usr/bin/swiftc -O -framework AppKit -o "$ICON_BIN" "$TRAY/generate_icon.swift"
"$ICON_BIN"
rm -f "$ICON_BIN"

echo "Compiling Swift menu bar app…"
rm -rf "$APP"
mkdir -p "$MACOS" "$RES"
/usr/bin/swiftc -O -framework AppKit -o "$MACOS/Grok Bot Updater" "$TRAY/main.swift"
cp "$CLI_STAGING" "$MACOS/grok-bot-updater"
chmod +x "$MACOS/grok-bot-updater"
cp "$TRAY/Info.plist" "$APP/Contents/Info.plist"
cp "$TRAY/assets/AppIcon.icns" "$RES/AppIcon.icns"
cp "$TRAY/assets/MenuBarIcon.png" "$RES/MenuBarIcon.png"
echo -n "APPL????" > "$APP/Contents/PkgInfo"

echo "Ad-hoc codesign…"
codesign --force --deep --sign - "$APP"

echo "Built: $APP"
echo "  • tray:  $MACOS/Grok Bot Updater"
echo "  • CLI:   $MACOS/grok-bot-updater"
