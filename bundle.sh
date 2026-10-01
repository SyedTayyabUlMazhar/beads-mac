#!/bin/bash
# Builds BeadsApp and assembles a real .app bundle in dist/. Pass --run to launch it.
set -euo pipefail
cd "$(dirname "$0")"

CONFIG=release
for arg in "$@"; do [ "$arg" = "--debug" ] && CONFIG=debug; done

[ -f Resources/AppIcon.icns ] || ./Design/make-icon.sh

swift build -c "$CONFIG"
BIN="$([ -f Resources/AppIcon.icns ] || ./Design/make-icon.sh

swift build -c "$CONFIG" --show-bin-path)/BeadsApp"

APP=dist/BeadsApp.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/BeadsApp"
# Release bundles ship stripped: debug symbols embed local build paths.
[ "$CONFIG" = "release" ] && strip -S "$APP/Contents/MacOS/BeadsApp"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "note: ad-hoc codesign skipped"

echo "built $APP"
for arg in "$@"; do
  if [ "$arg" = "--run" ]; then
    pkill -f "$APP/Contents/MacOS/BeadsApp" 2>/dev/null || true
    open "$APP"
    echo "launched"
  fi
done
