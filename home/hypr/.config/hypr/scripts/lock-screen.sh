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
# Hyprlock replaces a lock the bar holds without Hyprland telling the bar, so the bar hears it from here: handoff before
# hyprlock starts, released only after a real unlock. A failed or killed hyprlock sends nothing and the bar stays locked.
# The handoff gets half the usual limit, so a hung bar's fallback still starts inside logind's 5s sleep delay.
fallback() {
  exec 9>"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/qs-hyprlock.lock"
  flock -n 9 || exit 0
  pidof hyprlock >/dev/null && exit 0
  timeout 0.5 "$ipc" call lock handoff >/dev/null 2>&1
  start=$(date +%s%N)
  hyprlock --immediate-render --no-fade-in || exit 0
  [ $(($(date +%s%N) - start)) -gt 1000000000 ] || exit 0
  [ -x "$flag_script" ] && "$flag_script" clear
  timeout 1 "$ipc" call lock released >/dev/null 2>&1
  exit 0
}

pgrep -x qs >/dev/null || fallback

# A bar taking the lock under load can miss the 1s limit, so silence is not a failure: a hyprlock started then replaces
# the bar's lock, and only the handoff in fallback tells the bar.
# A bar silent for the lock request and 2 polls (about 3.5s) counts as hung. Hypridle's before_sleep lock runs inside
# logind's 5s sleep delay, so the fallback must start before that ends. One that answered once gets the full wait, so
# a bar that answers pending and then freezes before suspend can still let the machine sleep unlocked.
reply=$(timeout 1 "$ipc" call lock "$lock_fn" 2>/dev/null)
case "$reply" in
locked | secure) exit 0 ;;
ok | pending | "") ;;
*) fallback ;;
esac

# Hyprland confirms within 5s even when a surface never draws, so a wait that ends without "secure" gets hyprlock: the
# bar froze before it asked for the lock (pending covers its backdrop capture).
# qs ipc prints its own errors on stdout, so any other reply means the bar cannot lock.
answered=$reply
silent_polls=0
for _ in $(seq 24); do
  reply=$(timeout 1 "$ipc" call lock state 2>/dev/null)
  case "$reply" in
  locked | secure | handed-off) exit 0 ;;
  pending) answered=$reply ;;
  "") silent_polls=$((silent_polls + 1)) ;;
  *) fallback ;;
  esac
  # Pending also covers the backdrop capture, before the bar asks for the lock, so a bar that exits now never locks.
  pgrep -x qs >/dev/null || fallback
  [ -z "$answered" ] && [ "$silent_polls" -ge 2 ] && fallback
  sleep 0.25
done
fallback
