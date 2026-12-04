#!/bin/bash
# Builds the native Spotter.app into .build/Spotter.app with the Command Line Tools alone (ad-hoc signed: runs on this Mac).
# Usage: tools/build-app.sh [debug|release] [no-install]   (default release). Installs it as ~/Applications/Spotter.app,
# unless no-install (the Homebrew formula installs it itself). SWIFTPM_FLAGS passes extra flags to swift build.
# The `spotter` command goes inside the app (Contents/Helpers) and is linked as ~/.local/bin/spotter.
set -euo pipefail
cd "$(dirname "$0")/.."
CONF=${1:-release}
VERSION=$(sed -n 's/.*static let current = "\(.*\)".*/\1/p' Sources/SpotterCore/Updates.swift)
swift build -c "$CONF" ${SWIFTPM_FLAGS:-} --product SpotterApp
swift build -c "$CONF" ${SWIFTPM_FLAGS:-} --product spotter
APP=.build/Spotter.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Helpers"
cp ".build/$CONF/SpotterApp" "$APP/Contents/MacOS/Spotter"
cp ".build/$CONF/spotter" "$APP/Contents/Helpers/spotter"   # not in MacOS/: "spotter" and "Spotter" are one name on most Macs
cp Resources/Spotter.icns "$APP/Contents/Resources/"
# the preview was dev.spotter.native; its preferences come along once (Preferences.bring)
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
	<key>CFBundleName</key><string>Spotter</string>
	<key>CFBundleDisplayName</key><string>Spotter</string>
	<key>CFBundleIdentifier</key><string>dev.spotter.Spotter</string>
	<key>CFBundleExecutable</key><string>Spotter</string>
	<key>CFBundleIconFile</key><string>Spotter</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$VERSION</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>LSMinimumSystemVersion</key><string>26.0</string>
	<key>LSUIElement</key><true/>
	<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>Spotter template</string><key>CFBundleURLSchemes</key><array><string>spotter</string></array></dict></array>
	<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP/Contents/Helpers/spotter"
codesign --force --sign - "$APP"
[ "${2:-}" = no-install ] && exit 0
# installed in ~/Applications, so it shows in the Apps list and Spotlight (.build is hidden from both)
mkdir -p ~/Applications ~/.local/bin
rm -rf ~/Applications/Spotter.app
ditto "$APP" ~/Applications/Spotter.app
ln -sf ~/Applications/Spotter.app/Contents/Helpers/spotter ~/.local/bin/spotter
echo "Installed ~/Applications/Spotter.app (open it from Apps, or: open ~/Applications/Spotter.app)"
echo "The spotter command: ~/.local/bin/spotter"
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "Add ~/.local/bin to your PATH to type just 'spotter'.";; esac
