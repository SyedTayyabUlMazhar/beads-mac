#!/bin/bash
# Renders the app icon from Design/GenerateIcon.swift and builds Resources/AppIcon.icns.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
SET="$WORK/AppIcon.iconset"
mkdir -p "$SET" Resources

swift Design/GenerateIcon.swift "$WORK/icon-1024.png"

for size in 16 32 128 256 512; do
  sips -z $size $size "$WORK/icon-1024.png" --out "$SET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double "$WORK/icon-1024.png" --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
done

iconutil -c icns "$SET" -o Resources/AppIcon.icns
mkdir -p docs
sips -z 256 256 "$WORK/icon-1024.png" --out docs/icon.png >/dev/null
echo "built Resources/AppIcon.icns ($(du -h Resources/AppIcon.icns | cut -f1))"
