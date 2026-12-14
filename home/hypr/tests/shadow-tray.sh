#!/usr/bin/env bash
# Tests that the shadow's fake tray apps (`.claude/skills/shadow/fake_tray.py`) refuse every bus but a private
# runtime dir's own: the owner's runtime dir (also through `..` or a symlink), an unset runtime dir, and a bus that
# is not <runtime>/bus. Each refusal exits 2 before it connects, so no bus is needed. Skips without python3 gi.
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
fake=$(git -C "$here" rev-parse --show-toplevel)/.claude/skills/shadow/fake_tray.py
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0

if ! python3 -c 'import gi; gi.require_version("Gio", "2.0"); gi.require_version("GLibUnix", "2.0")' 2>/dev/null; then
  echo "shadow-tray: skipped (needs python3 with gi)"
  exit 0
fi

# runtime dir, bus address, what the case is
refuses() {
  local out rc
  out=$(env -i PATH="$PATH" ${1:+XDG_RUNTIME_DIR="$1"} DBUS_SESSION_BUS_ADDRESS="$2" timeout 5 python3 "$fake" 2>&1)
  rc=$?
  if ((rc != 2)) || ! grep -q refusing <<<"$out"; then
    failures=$((failures + 1))
    echo "FAIL the fake tray accepted $3 (exit $rc): $out" >&2
  fi
}

ln -s /run/user/1 "$work/owner-link"
mkdir "$work/run"
refuses /run/user/1 unix:path=/run/user/1/bus "the owner's bus"
refuses "" "unix:path=$work/run/bus" "an unset runtime dir"
refuses /tmp/../run/user/1 unix:path=/tmp/../run/user/1/bus "the owner's runtime dir through .."
refuses "$work/owner-link" "unix:path=$work/owner-link/bus" "the owner's runtime dir through a symlink"
refuses "$work/run" "unix:path=$work/run/other" "a bus outside <runtime>/bus"

# --long takes a count: argparse must accept 5 (the run then stops at the bus refusal) and reject a word.
out=$(env -i PATH="$PATH" XDG_RUNTIME_DIR=/run/user/1 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1/bus timeout 5 python3 "$fake" --long 5 2>&1)
grep -q refusing <<<"$out" || {
  failures=$((failures + 1))
  echo "FAIL --long 5 was not accepted: $out" >&2
}
out=$(env -i PATH="$PATH" XDG_RUNTIME_DIR=/run/user/1 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1/bus timeout 5 python3 "$fake" --long x 2>&1)
grep -q "invalid int" <<<"$out" || {
  failures=$((failures + 1))
  echo "FAIL --long x was not rejected: $out" >&2
}

((failures == 0)) || exit 1
echo "shadow-tray: ok"
