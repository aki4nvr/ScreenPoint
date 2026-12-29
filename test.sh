#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./build.sh --build-only
/usr/bin/swiftc -swift-version 5 Windows.swift Ink.swift tests/Marks.swift -o build/Checks
./build/Checks
p=build/ScreenPoint.app/Contents/MacOS/screenpoint
"$p" --help | grep -q "screenpoint show"
if "$p" unknown >/dev/null 2>&1; then exit 1; fi
tmp="$(mktemp -d)"
trap 'rm -f "$tmp/preview.png"; rmdir "$tmp"' EXIT
./demo.sh "$tmp/preview.png"
test -s "$tmp/preview.png"
echo "CLI and preview passed."
