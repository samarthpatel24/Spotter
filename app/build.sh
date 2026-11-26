#!/bin/bash
# Builds Spotter.app into app/build (ad-hoc signed: runs on this Mac). Usage: app/build.sh
set -euo pipefail
cd "$(dirname "$0")"
APP=build/Spotter.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/web"
swiftc -O -swift-version 5 Spotter.swift -o "$APP/Contents/MacOS/Spotter" \
  -framework AppKit -framework WebKit -framework Carbon -framework UserNotifications
cp Info.plist "$APP/Contents/"
cp Spotter.icns "$APP/Contents/Resources/"
cp ../web/demo.html ../web/home.html ../web/spotter.css ../web/kit.js ../web/icons-tabler.js "$APP/Contents/Resources/web/"
codesign --force --sign - "$APP"
echo "Built $(pwd)/$APP"
