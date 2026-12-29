#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [ "$#" -gt 1 ]; then echo "Usage: ./demo.sh [output.png]" >&2; exit 1; fi
if [ "$#" -eq 0 ] && [ ! -x "$HOME/.local/bin/screenpoint" ]; then
    echo "Run ./build.sh first." >&2
    exit 1
fi
mkdir -p build
/usr/bin/swiftc -O -whole-module-optimization -swift-version 5 Ink.swift examples/Switch.swift -o build/SwitchDemo
exec ./build/SwitchDemo "$@"
