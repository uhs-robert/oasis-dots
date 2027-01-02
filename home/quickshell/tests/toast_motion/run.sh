#!/usr/bin/env bash
# The toast-motion check: floating toasts that come, go and move in the middle of each other's motion (see shell.qml).
# Runs the real toast stack from a copy of the Quickshell tree in a headless qs.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Short root under the runtime dir: qs binds its socket below it and the check TMPDIR leaves little room under 107 bytes.
base="${XDG_RUNTIME_DIR:-}"
[[ -n "$base" && -d "$base" && -w "$base" ]] || base=/tmp
tmp="$(mktemp -d "$base/df-tm.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
cp -RL "$here/../../.config/quickshell" "$tmp/cfg"
cp "$here/shell.qml" "$here/../Sequencer.qml" "$tmp/cfg/"
# The shell unplugs the machine itself.
cp "$here/PowerSource.qml" "$tmp/cfg/core/"
# There is no layer shell offscreen, so the stack runs in a plain window without its placement and keyboard lines.
toasts="$tmp/cfg/features/notifications/NotificationToasts.qml"
sed -i -E 's/^PanelWindow \{/FloatingWindow {/; /^    (WlrLayershell|exclusionMode|anchors|margins)[.:]/d' "$toasts"
grep -q '^FloatingWindow {' "$toasts"
mkdir -m 700 "$tmp/run" "$tmp/home"
status=0
out="$(env -i PATH="$PATH" HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" QT_QPA_PLATFORM=offscreen RESULT="$tmp/result" timeout 120 qs -p "$tmp/cfg" 2>&1)" || status=$?
if [[ ! -s "$tmp/result" ]]; then
  echo "toast-motion: no result"
  echo "$out" | tail -30
  exit 1
fi
cat "$tmp/result"
if ((status != 0)); then
  echo "toast-motion: qs exited with $status"
  echo "$out" | tail -30
  exit 1
fi
if grep -E "Notification(Toasts|ToastCard).qml.*Error" <<<"$out"; then exit 1; fi
if grep -q "^FAIL" "$tmp/result"; then exit 1; fi
