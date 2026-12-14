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
# hyprlock starts. After a real unlock a bar still handed-off holds a dead lock, so it is restarted, never told to drop
# the lock: an IPC call that unlocks would let any process unlock the session. A hyprlock that exits non-zero (crash,
# kill) restarts the bar too, with the lock flag kept or written, so the new bar locks again: the session never opens
# without PAM.
# A short hyprlock that exits 0 restarts nothing.

# The bar's reply to `lock handoff` is its state afterwards: handed-off, or unlocked when it holds no lock to hand over.
# The first try is short so a fast bar costs nothing; a second one tells a slow bar apart from a silent one. A bar found
# hung gets one try only: it will not answer a second, and hypridle's lock must be up inside logind's 5s sleep delay.
# Hyprlock starts either way.
handoff_bar() {
  local limit reply
  for limit in 0.5 0.75; do
    [ "$limit" = 0.75 ] && [ -n "${bar_hung:-}" ] && break
    reply=$(timeout "$limit" "$ipc" call lock handoff 2>/dev/null)
    case "$reply" in handed-off | unlocked) return 0 ;; esac
  done
  logger -t lock-screen "handoff got no confirmation (last reply '$reply'); hyprlock starts anyway, the bar may read secure"
}

# The bar state once hyprlock exited. A bar busy right after an unlock can miss one read, which would skip the restart.
bar_state() {
  local reply
  for _ in 1 2 3; do
    reply=$(timeout 1 "$ipc" call lock state 2>/dev/null)
    [ -n "$reply" ] && break
  done
  [ -n "$reply" ] || logger -t lock-screen "no lock state from the bar after hyprlock; no restart"
  printf '%s' "$reply"
}

fallback() {
  local start status restart_verb=restart-bar
  exec 9>"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/qs-hyprlock.lock"
  flock -n 9 || exit 0
  pidof hyprlock >/dev/null && exit 0
  handoff_bar
  start=$(date +%s%N)
  hyprlock --immediate-render --no-fade-in
  status=$?
  if [ "$status" -eq 0 ]; then
    [ $(($(date +%s%N) - start)) -gt 1000000000 ] || exit 0
    [ -x "$flag_script" ] && "$flag_script" clear
  else
    logger -t lock-screen "hyprlock exited with status $status; the restarted bar locks again"
    restart_verb=restart-locked
  fi
  # Released first, so a lock during the restart can still start its own hyprlock.
  exec 9>&-
  [ "$(bar_state)" = handed-off ] && [ -x "$flag_script" ] && "$flag_script" "$restart_verb"
  exit 0
}

# A bar that answers "already locked" while Hyprland shows no lock is stale (#1889), so a lock request would do nothing for
# good. lock-flag clear-stale answers 0 only when Hyprland clearly shows no lock, and then clears the flag; the bar is
# restarted without a relock and the lock is asked again once, through this same path (LOCK_SCREEN_RETRIED stops a loop).
# Locked or cannot tell (1, 2) changes nothing: a restart never drops a lock, but only a clear answer may clear the flag.
# The stale bar cannot start a lock between the check and the clear, since it answers every lock request as already locked.
# The check costs one hyprctl call and only on this already-locked answer, so a normal lock is not delayed.
stale_lock_or_exit() {
  [ -z "${LOCK_SCREEN_RETRIED:-}" ] && [ -x "$flag_script" ] || exit 0
  "$flag_script" clear-stale || exit 0
  logger -t lock-screen "bar reads locked but Hyprland shows no lock; restarting it without a relock, then locking"
  restart="$HOME/.config/hypr/scripts/restart-bar.sh"
  "$restart" stop && "$restart" start || {
    logger -t lock-screen "bar restart failed; hyprlock locks instead"
    fallback
  }
  # A bar just started answers lock requests with an error text for a moment, which would send the retry to hyprlock.
  # Bounded: 20 reads, 0.25s apart; the retry goes ahead either way.
  for _ in $(seq 20); do
    [ "$(timeout 1 "$ipc" call lock state 2>/dev/null)" = unlocked ] && break
    sleep 0.25
  done
  LOCK_SCREEN_RETRIED=1 exec "$0" "$@"
}

pgrep -x qs >/dev/null || fallback

# A bar taking the lock under load can miss the 1s limit, so silence is not a failure: a hyprlock started then replaces
# the bar's lock, and only the handoff in fallback tells the bar.
# A bar silent for the lock request and 2 polls (about 3.5s) counts as hung. Hypridle's before_sleep lock runs inside
# logind's 5s sleep delay, so the fallback must start before that ends. One that answered once gets the full wait, so
# a bar that answers pending and then freezes before suspend can still let the machine sleep unlocked.
reply=$(timeout 1 "$ipc" call lock "$lock_fn" 2>/dev/null)
case "$reply" in
locked | secure) stale_lock_or_exit "$@" ;;
# The bar holds a lock a hyprlock replaced, which guards nothing once that hyprlock exited.
handed-off) fallback ;;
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
  [ -z "$answered" ] && [ "$silent_polls" -ge 2 ] && bar_hung=1 fallback
  sleep 0.25
done
fallback
