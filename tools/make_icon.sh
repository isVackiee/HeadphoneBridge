#!/bin/bash
# 从 Resources/logo.png 生成 Resources/AppIcon.icns
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RES="$ROOT/Resources"
WORK="$ROOT/build/icon"
mkdir -p "$WORK"
xcrun swiftc -O -o "$WORK/squircle" "$ROOT/tools/squircle.swift"
"$WORK/squircle" "$RES/logo.png" "$WORK/AppIcon_1024.png" 1024
rm -rf "$WORK/AppIcon.iconset"
mkdir -p "$WORK/AppIcon.iconset"
for sz in 16 32 128 256 512; do
  sips -z $sz $sz "$WORK/AppIcon_1024.png" --out "$WORK/AppIcon.iconset/icon_${sz}x${sz}.png" >/dev/null
  dbl=$((sz * 2))
  sips -z $dbl $dbl "$WORK/AppIcon_1024.png" --out "$WORK/AppIcon.iconset/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/AppIcon.iconset" -o "$RES/AppIcon.icns"
echo "Icon: $RES/AppIcon.icns"
