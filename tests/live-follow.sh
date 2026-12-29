#!/bin/bash
# Run after ./test.sh in a logged-in desktop session, with no active guide.
set -euo pipefail
cd "$(dirname "$0")/.."
p="$PWD/build/ScreenPoint.app/Contents/MacOS/screenpoint"
test "$("$p" status)" = idle || { echo "An active guide is in use"; exit 1; }
dir="$(mktemp -d)"
field() { /usr/bin/plutil -extract "$1" raw -o - -; }
expect_state() {
  local receipt
  for i in {1..30}; do
    receipt=$("$p" status)
    test "$(field id <<<"$receipt")" = "$id" || return 1
    if test "$(field state <<<"$receipt")" = "$1"; then return 0; fi
    sleep 0.1
  done
  echo "Expected $1, got $receipt" >&2
  return 1
}
cleanup() {
  if [ -n "${next:-${id:-}}" ]; then "$p" clear "${next:-$id}" >/dev/null 2>&1 || true; fi
  touch "$dir/stop"
  if [ -n "${cover:-}" ]; then wait "$cover" || true; fi
  if [ -n "${fixture:-}" ]; then wait "$fixture" || true; fi
  rm -f "$dir"/{window,open,close,stop,uncover,FollowMenu}
  rmdir "$dir"
}
trap cleanup EXIT
/usr/bin/swiftc -parse-as-library tests/FollowMenu.swift -o "$dir/FollowMenu"
"$dir/FollowMenu" "$dir" &
fixture=$!
for i in {1..50}; do [ -s "$dir/window" ] && break; sleep 0.1; done
target="#$(cat "$dir/window")"
for i in {1..40}; do
  if "$p" windows "$target" 2>/dev/null | grep -q "420x300"; then break; fi
  sleep 0.1
done
"$p" windows "$target" | grep -q "420x300"
mark='[{"kind":"oval","rect":[80,90,100,48],"at":[240,90],"label":"Target"}]'
first=$("$p" show "$target" 420 300 15 --follow <<<"$mark")
echo "$first"
id=$(field id <<<"$first")
test "$(field state <<<"$first")" = shown
"$dir/FollowMenu" "$dir" cover &
cover=$!
expect_state target-covered
touch "$dir/uncover"
wait "$cover"
unset cover
expect_state shown
echo 'Cross-process panel occlusion and recovery passed.'
test "$(field state <<<"$("$p" wait "$id" 1)")" = timeout
touch "$dir/open"
popup=$("$p" wait "$id" 4)
echo "$popup"
test "$(field change.reason <<<"$popup")" = popup
test "$(field change.layer <<<"$popup")" = 101
menu="#$(field change.window <<<"$popup")"
width=$(field change.frame.2 <<<"$popup")
height=$(field change.frame.3 <<<"$popup")
box=$(printf '[{"kind":"box","rect":[%d,%d,100,24]}]' "$((width / 2 - 50))" "$((height / 2))")
second=$("$p" show "$menu" "$width" "$height" 15 --follow --after "$id" <<<"$box")
echo "$second"
test "$(field state <<<"$second")" = shown
test "$(field passthrough <<<"$second")" = true
next=$(field id <<<"$second")
"$dir/FollowMenu" check "$(field process <<<"$second")" "${menu#\#}"
test "$(field state <<<"$("$p" wait "$id" 1)")" = stopped
if "$p" show "$target" 420 300 --after "$id" <<<"$mark" 2>/dev/null; then exit 1; fi
if "$p" clear "$id" 2>/dev/null; then exit 1; fi
touch "$dir/close"
closed=$("$p" wait "$next" 4)
echo "$closed"
test "$(field state <<<"$closed")" = changed
test "$(field change.reason <<<"$closed")" = disappeared
test "$(field id <<<"$("$p" status)")" = "$next"
"$p" clear "$next"
test "$(field state <<<"$("$p" wait "$next" 1)")" = stopped
if "$p" show "$target" 420 300 --after "$next" <<<"$mark" 2>/dev/null; then exit 1; fi
echo 'Native menu follow passed.'
