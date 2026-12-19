#!/usr/bin/env bash
# hypr/.config/hypr/scripts/lock-screen.sh
# Locks with the Quickshell lock screen; falls back to hyprlock when the bar is not running or cannot lock.
# Usage: lock-screen.sh [--auto | --before-sleep]; --auto marks an idle, sleep or lid lock, whose lock music waits for a
# key. --before-sleep is --auto for hypridle's before_sleep_cmd, which also runs under a deadline (see out_of_budget).

ipc="$HOME/.config/hypr/scripts/qs-ipc"
flag_script="$HOME/.config/quickshell/scripts/lock-flag"
lock_fn=lock
before_sleep=0
[ "${1:-}" = "--auto" ] && lock_fn=lock_auto
[ "${1:-}" = "--before-sleep" ] && lock_fn=lock_auto before_sleep=1
# EPOCHREALTIME's separator follows the locale, so both are stripped.
started_us=${EPOCHREALTIME/[.,]/}
# Only a hyprlock on this Hyprland counts, not one in a shadow. Without Quickshell any hyprlock does.
if [ -x "$flag_script" ]; then "$flag_script" hyprlock-running && exit 0; else pidof hyprlock >/dev/null && exit 0; fi

# lock-flag runs hyprlock under the shared mutex and restarts a bar that hyprlock took the lock from, once hyprlock exits.
# Without Quickshell there is no bar to restart, so hyprlock runs here under the same mutex.
fallback() {
  [ -x "$flag_script" ] && exec "$flag_script" hyprlock
  exec 9>"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/qs-hyprlock.lock"
  flock -n 9 || exit 0
  pidof hyprlock >/dev/null && exit 0
  exec hyprlock --immediate-render --no-fade-in
}

# A bar that answers "already locked" while Hyprland shows no lock is stale (#1889): a hyprlock took its lock over and
# unlocked, so the bar's lock guards nothing and a lock request would do nothing for good. Only a bar reading secure
# counts: a pending lock shows no LOCK in Hyprland yet, and must be left to finish. A bar silent on its state cannot be
# trusted, so hyprlock locks. Only a clear "no lock" from
# `lock-flag compositor-locked` (exit 1) starts hyprlock. Its restart then replaces the stale bar. Exit 2 (cannot tell)
# trusts the bar and leaves a journal line. The check runs only on that answer, so a normal lock is not delayed.
stale_lock_or_exit() {
  local state status=0
  [ -x "$flag_script" ] || exit 0
  out_of_budget 1000 && fallback
  state=$(timeout 1 "$ipc" call lock state 2>/dev/null)
  [ -n "$state" ] || fallback
  [ "$state" = secure ] || exit 0
  out_of_budget 3000 && fallback
  "$flag_script" compositor-locked || status=$?
  case $status in
  0) exit 0 ;;
  1)
    logger -t lock-screen "bar reads secure but Hyprland shows no lock; hyprlock locks"
    fallback
    ;;
  *)
    logger -t lock-screen "Hyprland could not say whether the session is locked (status $status); bar reads secure, left alone"
    exit 0
    ;;
  esac
}

# Hypridle's before_sleep lock runs inside logind's 5s sleep delay, so hyprlock must start by about 4s. A --before-sleep
# lock skips a query whose worst case (milliseconds) no longer fits in that budget and starts hyprlock instead. Idle, lid
# and plain locks have no deadline. Hyprlock replacing a lock the bar holds is the same fallback a stale bar gets, and
# the restart after it repairs the bar.
out_of_budget() {
  [ "$before_sleep" = 1 ] || return 1
  [ $((4000000 - (${EPOCHREALTIME/[.,]/} - started_us))) -lt $(($1 * 1000)) ]
}

# A bar that restarted itself after a crash is a process named `quickshell` with no arguments, and a crash report window is
# one too, so no process name or command line finds the bar; `qs list` shows only running bars. --all: a test bar is not
# in the default config (--all also lifts the display filter). The lock request below still goes through qs-ipc, which
# cannot find a relaunched test bar (no `-n` on its command line), so that lock falls back to hyprlock; a relaunched
# default-config bar is reached. A list with no bar is a plain-text notice, not `[]`. The 1s limit counts a stalled
# `qs list` as no bar, which is hyprlock, like every other query here.
bar_running() {
  [[ $(timeout 1 qs list --all --json 2>/dev/null) == "["*"{"* ]]
}

bar_running || fallback

# A bar taking the lock under load can miss the 1s limit, so silence is not a failure: a hyprlock started then replaces
# the bar's lock, and the restart after it drops the bar's.
# A bar silent for the lock request and 2 polls (about 3.5s) counts as hung. Hypridle's before_sleep lock runs inside
# logind's 5s sleep delay, so the fallback must start before that ends. One that answered once gets the full wait, so
# a bar that answers pending and then freezes before suspend can still let the machine sleep unlocked.
reply=$(timeout 1 "$ipc" call lock "$lock_fn" 2>/dev/null)
case "$reply" in
locked | secure) stale_lock_or_exit ;;
ok | pending | "") ;;
*) fallback ;;
esac

# Hyprland confirms within 5s even when a surface never draws, so a wait that ends without "secure" gets hyprlock: the
# bar froze before it asked for the lock (pending covers its backdrop capture).
# qs ipc prints its own errors on stdout, so any other reply means the bar cannot lock.
answered=$reply
silent_polls=0
for _ in $(seq 24); do
  out_of_budget 1250 && fallback
  reply=$(timeout 1 "$ipc" call lock state 2>/dev/null)
  case "$reply" in
  locked) exit 0 ;;
  # A bar silent on the lock request may never have taken it, and a stale bar reads secure too.
  secure)
    [ -n "$answered" ] && exit 0
    stale_lock_or_exit
    ;;
  pending) answered=$reply ;;
  "") silent_polls=$((silent_polls + 1)) ;;
  *) fallback ;;
  esac
  # Pending also covers the backdrop capture, before the bar asks for the lock, so a bar that exits now never locks.
  # The list query (1s limit) and the sleep below must still fit the budget; without room the query is skipped, and a bar
  # that is gone answers the next bar query with an error, which is hyprlock too.
  out_of_budget 1250 || bar_running || fallback
  [ -z "$answered" ] && [ "$silent_polls" -ge 2 ] && fallback
  sleep 0.25
done
fallback
