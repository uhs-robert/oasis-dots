#!/usr/bin/env bash
# The picker-list check: rows of an open Settings choice list survive a scroll and always show the right option. Runs
# shell.qml against a copy of the Quickshell tree in a headless qs.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Short root under the runtime dir: qs binds its socket below it and the check TMPDIR leaves little room under 107 bytes.
base="${XDG_RUNTIME_DIR:-}"
[[ -n "$base" && -d "$base" && -w "$base" ]] || base=/tmp
tmp="$(mktemp -d "$base/df-pl.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
cp -RL "$here/../../.config/quickshell" "$tmp/cfg"
cp "$here/shell.qml" "$here/../Sequencer.qml" "$tmp/cfg/"
mkdir -m 700 "$tmp/run" "$tmp/home"
out="$(env -i PATH="$PATH" HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" QT_QPA_PLATFORM=offscreen RESULT="$tmp/result" timeout 60 qs -p "$tmp/cfg" 2>&1)" || true
if [[ ! -s "$tmp/result" ]]; then
  echo "picker-list: no result"
  echo "$out" | tail -30
  exit 1
fi
cat "$tmp/result"
# A row that reads an option the page no longer has logs a TypeError and shows nothing wrong.
if grep "PickerList.qml.*Error" <<<"$out"; then exit 1; fi
if grep -q "^FAIL" "$tmp/result"; then exit 1; fi
