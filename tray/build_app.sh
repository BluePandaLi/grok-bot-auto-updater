#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TRAY="$ROOT/tray"
APP="$ROOT/Grok Bot Keeper.app"
MACOS="$APP/Contents/MacOS"
RES="$APP/Contents/Resources"
ICON_BIN="$TRAY/.generate_icon"
CLI_STAGING="$ROOT/grok-bot-keeper"

echo "Building updater CLI…"
"$ROOT/build.sh"

echo "Generating icons…"
/usr/bin/swiftc -O -framework AppKit -o "$ICON_BIN" "$TRAY/generate_icon.swift"
"$ICON_BIN"
rm -f "$ICON_BIN"

echo "Compiling Swift menu bar app…"
rm -rf "$APP"
mkdir -p "$MACOS" "$RES"
/usr/bin/swiftc -O -framework AppKit -o "$MACOS/Grok Bot Keeper" "$TRAY/main.swift"
cp "$CLI_STAGING" "$MACOS/grok-bot-keeper"
chmod +x "$MACOS/grok-bot-keeper"
cp "$TRAY/Info.plist" "$APP/Contents/Info.plist"
cp "$TRAY/assets/AppIcon.icns" "$RES/AppIcon.icns"
cp "$TRAY/assets/MenuBarIcon.png" "$RES/MenuBarIcon.png"
echo "Copying menu localizations…"
for lproj in "$TRAY"/l10n/*.lproj; do
  dest="$RES/$(basename "$lproj")"
  mkdir -p "$dest"
  cp "$lproj/Localizable.strings" "$dest/Localizable.strings"
done
echo -n "APPL????" > "$APP/Contents/PkgInfo"

echo "Ad-hoc codesign…"
codesign --force --deep --sign - "$APP"

echo "Built: $APP"
echo "  • tray:  $MACOS/Grok Bot Keeper"
echo "  • CLI:   $MACOS/grok-bot-keeper"
