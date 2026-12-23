#!/bin/bash
# Build, ad-hoc sign, install to /Applications, put the `fox` CLI in ~/.local/bin, relaunch.
set -euo pipefail
[ -d /Applications/Xcode.app ] && export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd "$(dirname "$0")"
swift build -c release
APP=build/GladisFox.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/GladisFox "$APP/Contents/MacOS/GladisFox"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
mkdir -p ~/.local/bin
cp .build/release/fox ~/.local/bin/fox
pkill -x GladisFox || true
rm -rf /Applications/GladisFox.app
cp -R "$APP" /Applications/GladisFox.app
open /Applications/GladisFox.app
echo "Installed /Applications/GladisFox.app and ~/.local/bin/fox"
