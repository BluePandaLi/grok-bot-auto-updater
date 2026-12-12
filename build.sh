#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/grok-bot-updater"

echo "Compiling Swift updater CLI…"
swift build -c release --product grok-bot-updater --package-path "$ROOT"
BIN="$(swift build -c release --show-bin-path --package-path "$ROOT")/grok-bot-updater"
cp "$BIN" "$OUT"
chmod +x "$OUT"
echo "Built: $OUT"
