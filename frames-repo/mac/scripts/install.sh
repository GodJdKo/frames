#!/bin/bash
# Builds Frames and installs it in /Applications, where Spotlight can find it.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build_app.sh
DEST=/Applications/Frames.app
if [ -e "$DEST" ]; then
  # Only ever replace our own app.
  ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$DEST/Contents/Info.plist" 2>/dev/null || true)
  [ "$ID" = "local.frames.app" ] || { echo "$DEST is a different app; not replacing it."; exit 1; }
fi
pkill -x Frames 2>/dev/null && sleep 1 || true
ditto build/Frames.app "$DEST"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST"
mdimport "$DEST"
# Leave a single copy, so Spotlight lists Frames once.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$PWD/build/Frames.app" 2>/dev/null || true
rm -rf ./build/Frames.app
echo "Installed $DEST"
