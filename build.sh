#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/grok-bot-updater"

echo "Compiling Swift updater CLI…"
# shellcheck disable=SC2086
/usr/bin/swiftc -O -o "$OUT" "$ROOT"/Sources/*.swift
chmod +x "$OUT"
echo "Built: $OUT"
