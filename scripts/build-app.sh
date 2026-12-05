#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
swift build -c release
APP=build/MagicBox.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/MagicBox "$APP/Contents/MacOS/MagicBox"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "$APP"
