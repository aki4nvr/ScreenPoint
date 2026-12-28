#!/bin/bash
# With a visible KiCad project manager at the size of the example. Replaces active marks.
set -eu
cd "$(dirname "$0")/.."
p="$HOME/.local/bin/screenpoint"
"$p" windows KiCad
"$p" clear
if echo '[{"kind":"oval","rect":[2,3]}]' | "$p" show KiCad 1882 1292 1; then exit 1; fi
if "$p" show KiCad 1882 777 1 < kicad.json; then exit 1; fi
"$p" show KiCad 1882 1292 15 < kicad.json
"$p" status | grep '"passthrough":true'
"$p" show KiCad 1882 1292 2 <<'JSON'
[{"kind":"pen","points":[725,175,785,171,874,175,938,169],"color":"gold"},
 {"kind":"arrow","points":[1120,120,958,114],"color":"gold"},
 {"kind":"text","label":"原理图编辑器","at":[1130,76]}]
JSON
sleep 3
"$p" status | grep idle
"$p" show KiCad 1882 1292 10 < kicad.json
"$p" clear
"$p" status | grep idle
