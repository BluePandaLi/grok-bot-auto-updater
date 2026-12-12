#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/grok-bot-keeper"

echo "Compiling Swift updater CLI…"
swift build -c release --product grok-bot-keeper --package-path "$ROOT"
BIN="$(swift build -c release --show-bin-path --package-path "$ROOT")/grok-bot-keeper"
cp "$BIN" "$OUT"
chmod +x "$OUT"
echo "Built: $OUT"
