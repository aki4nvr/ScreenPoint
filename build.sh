#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="$HOME/Applications/ScreenPoint.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>screenpoint</string>
<key>CFBundleIdentifier</key><string>local.screenpoint.guide</string>
<key>CFBundleName</key><string>ScreenPoint</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
/usr/bin/swiftc -O -swift-version 5 Windows.swift Ink.swift main.swift -o "$app/Contents/MacOS/screenpoint"
/usr/bin/codesign --force --sign - "$app"
mkdir -p "$HOME/.local/bin"
link="$HOME/.local/bin/screenpoint"
if [ ! -e "$link" ] && [ ! -L "$link" ]; then ln -s "$app/Contents/MacOS/screenpoint" "$link"; fi
