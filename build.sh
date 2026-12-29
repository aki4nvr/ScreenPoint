#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != "--build-only" ]; }; then
    echo "Usage: ./build.sh [--build-only]" >&2
    exit 1
fi
app="$PWD/build/ScreenPoint.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp assets/ScreenPoint.icns assets/MenuBarTemplate.svg "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>screenpoint</string>
<key>CFBundleIdentifier</key><string>local.screenpoint.guide</string>
<key>CFBundleName</key><string>ScreenPoint</string>
<key>CFBundleIconFile</key><string>ScreenPoint.icns</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>0.1.1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
/usr/bin/swiftc -O -whole-module-optimization -swift-version 5 Windows.swift Ink.swift main.swift -o "$app/Contents/MacOS/screenpoint"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict "$app"
if [ "$#" -eq 1 ]; then exit 0; fi

dest="$HOME/Applications/ScreenPoint.app"
link="$HOME/.local/bin/screenpoint"
binary="$dest/Contents/MacOS/screenpoint"
if [ -L "$dest" ] || { [ -e "$dest" ] && [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$dest/Contents/Info.plist" 2>/dev/null || true)" != local.screenpoint.guide ]; }; then
    echo "Refusing to replace unrelated $dest" >&2
    exit 1
fi
if { [ -L "$link" ] || [ -e "$link" ]; } && [ "$(readlink "$link" || true)" != "$binary" ]; then
    echo "Another command exists at $link" >&2
    exit 1
fi
mkdir -p "$HOME/Applications" "$HOME/.local/bin"
/usr/bin/ditto "$app" "$dest"
/usr/bin/codesign --verify --strict "$dest"
if [ ! -L "$link" ]; then ln -s "$binary" "$link"; fi
echo "Installed $link"
