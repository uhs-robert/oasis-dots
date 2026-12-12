#!/usr/bin/env bash
# hypr/.config/hypr/scripts/lock-screen.sh
# Locks with the Quickshell lock screen; falls back to hyprlock when the bar is not running or cannot lock.
# Usage: lock-screen.sh [--auto]; --auto marks an idle, sleep or lid lock, whose lock music waits for a key.

ipc="$HOME/.config/hypr/scripts/qs-ipc"
flag_script="$HOME/.config/quickshell/scripts/lock-flag"
lock_fn=lock
[ "${1:-}" = "--auto" ] && lock_fn=lock_auto
pidof hyprlock >/dev/null && exit 0

# Serialized with lock-flag's hyprlock; a hyprlock that ran over 1s held the lock, so its exit is a real unlock.
fallback() {
  exec 9>"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/qs-hyprlock.lock"
  flock -n 9 || exit 0
  pidof hyprlock >/dev/null && exit 0
  start=$(date +%s%N)
  hyprlock --immediate-render --no-fade-in || exit 0
  if [ $(($(date +%s%N) - start)) -gt 1000000000 ] && [ -x "$flag_script" ]; then "$flag_script" clear; fi
  exit 0
}

pgrep -x qs >/dev/null || fallback

# A bar taking the lock under load can miss the 1s limit, so silence is not a failure: a hyprlock started then replaces
# the bar's lock without telling it, and the bar reads "secure" until it restarts. Hyprlock started by hand does the
# same; only a bar restart clears that.
# A bar silent for the lock request and 4 polls (about 6s) counts as hung; one that answered once gets the full wait.
reply=$(timeout 1 "$ipc" call lock "$lock_fn" 2>/dev/null)
case "$reply" in
locked | secure) exit 0 ;;
ok | pending | "") ;;
*) fallback ;;
esac

# Hyprland confirms within 5s even when a surface never draws, so pending at the end counts as locked.
answered=$reply
silent_polls=0
for _ in $(seq 24); do
  reply=$(timeout 1 "$ipc" call lock state 2>/dev/null)
  case "$reply" in
  locked | secure) exit 0 ;;
  unlocked | failed) fallback ;;
  "")
    if [ -z "$answered" ]; then
      silent_polls=$((silent_polls + 1))
      [ "$silent_polls" -ge 4 ] && fallback
    fi
    ;;
  *) answered=$reply ;;
  esac
  sleep 0.25
done
