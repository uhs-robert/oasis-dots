#!/usr/bin/env bash
# Tests scripts/lock-screen.sh against a fake qs-ipc and stubs: the Quickshell lock first, hyprlock when the bar is not
# running, does not answer or cannot lock. Also the hyprlock of quickshell's scripts/lock-flag, which tells the bar the
# same way and restarts it the same way. Clock and sleep are fake, so only the one real-time case waits (about 4s).
# An unstubbed run locks the owner's screen, so PATH holds the stubs and a few named tools and nothing else, and the
# test aborts before its first case if a dangerous command resolves anywhere else.
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
script=$here/../.config/hypr/scripts/lock-screen.sh
real_flag_script=$here/../../quickshell/.config/quickshell/scripts/lock-flag
work=$(mktemp -d) || exit 1
trap 'rm -rf "$work"' EXIT
stubs=$work/stubs
tools=$work/tools
home=$work/home
ipc=$home/.config/hypr/scripts/qs-ipc
flag_script=$home/.config/quickshell/scripts/lock-flag
restart_bar=$home/.config/hypr/scripts/restart-bar.sh
log=$work/log
mkdir -p "$stubs" "$tools" "${ipc%/*}" "${flag_script%/*}" "$work/runtime"

for tool in bash cat env flock jq rm seq; do
  ln -s "$(type -P "$tool")" "$tools/$tool" || exit 1
done
real_sleep=$(type -P sleep)
real_timeout=$(type -P timeout)

cat >"$work/logger" <<'STUB'
#!/usr/bin/env bash
printf -v args ' [%s]' "$@"
echo "${0##*/}$args" >>"$LOG"
STUB
for name in pkill systemctl hypridle systemd-inhibit setsid powerprofilesctl hyprctl loginctl logger; do
  ln -s "$work/logger" "$stubs/$name"
done
ln -s "$work/logger" "$flag_script"
ln -s "$work/logger" "$restart_bar"
# lock-flag reaches its bar by pid; $BAR_STATE is that bar's answer to `lock state`, $QS_LIST the default-config bars
# `qs list` shows (restart-bar.sh restarts only those).
cat >"$stubs/qs" <<'STUB'
#!/usr/bin/env bash
printf -v args ' [%s]' "$@"
echo "qs$args" >>"$LOG"
[ "${*: -1}" = state ] && echo "$BAR_STATE"
[ "$1" = list ] && echo "$QS_LIST"
exit 0
STUB

# Each call takes the next word of $REPLIES, and the last word repeats. "-" is a bar that does not answer in time,
# "hang" one that really hangs (for the timing case).
cat >"$ipc" <<'STUB'
#!/usr/bin/env bash
[ "${TIME_LIMITED:-}" = 1 ] || echo "no time limit" >>"$LOG"
echo "ipc $*" >>"$LOG"
read -r call <"$WORK/ipc-calls"
echo $((call + 1)) >"$WORK/ipc-calls"
read -ra replies <<<"$REPLIES"
last=$((${#replies[@]} - 1))
reply=${replies[call < last ? call : last]}
[ "$reply" = - ] && exit 124
[ "$reply" = hang ] && exec "$REAL_SLEEP" 5
echo "$reply"
STUB
# The real limit of 1s would cut off the fake qs-ipc on a loaded machine. The handoff alone gets 0.5s.
cat >"$stubs/timeout" <<'STUB'
#!/usr/bin/env bash
limit=1
[ "${*: -1}" = handoff ] && [ "${2##*/}" = qs-ipc ] && limit=0.5
[ "$1" = "$limit" ] || echo "unexpected: timeout $1 for ${*: -1}" >>"$LOG"
[ "${REAL_TIME:-}" = 1 ] && TIME_LIMITED=1 exec "$REAL_TIMEOUT" "$@"
shift
TIME_LIMITED=1 exec "$@"
STUB
cat >"$stubs/sleep" <<'STUB'
#!/usr/bin/env bash
echo "sleep [$*]" >>"$LOG"
[ "${REAL_TIME:-}" = 1 ] && exec "$REAL_SLEEP" "$@"
exit 0
STUB
# Each call takes the next word of $QS ("up" or "down"), and the last word repeats.
cat >"$stubs/pgrep" <<'STUB'
#!/usr/bin/env bash
[ "$*" = "-x qs" ] || echo "unexpected: pgrep $*" >>"$LOG"
read -r call <"$WORK/pgrep-calls"
echo $((call + 1)) >"$WORK/pgrep-calls"
read -ra states <<<"$QS"
last=$((${#states[@]} - 1))
[ "${states[call < last ? call : last]}" = up ]
STUB
# hyprlock counts as running from call number $HYPRLOCK_FROM on.
cat >"$stubs/pidof" <<'STUB'
#!/usr/bin/env bash
[ "$*" = hyprlock ] || echo "unexpected: pidof $*" >>"$LOG"
read -r call <"$WORK/pidof-calls"
echo $((call + 1)) >"$WORK/pidof-calls"
[ $((call + 1)) -ge "$HYPRLOCK_FROM" ]
STUB
cat >"$stubs/date" <<'STUB'
#!/usr/bin/env bash
[ "$*" = +%s%N ] || echo "unexpected: date $*" >>"$LOG"
cat "$WORK/clock"
STUB
# HYPRLOCK_EXIT=crash ends it with SIGSEGV.
cat >"$stubs/hyprlock" <<'STUB'
#!/usr/bin/env bash
echo "hyprlock $*" >>"$LOG"
echo "$EPOCHREALTIME" >"$WORK/hyprlock-at"
read -r now <"$WORK/clock"
echo $((now + HYPRLOCK_MS * 1000000)) >"$WORK/clock"
[ "$HYPRLOCK_EXIT" = crash ] && kill -SEGV $$
exit "$HYPRLOCK_EXIT"
STUB
chmod +x "$work/logger" "$ipc" "$stubs"/*

PATH=$stubs:$tools
hash -r

for name in pgrep pkill systemctl hypridle systemd-inhibit setsid powerprofilesctl hyprctl hyprlock qs loginctl logger sleep timeout pidof date; do
  if [ "$(type -P "$name")" != "$stubs/$name" ] || [ ! -x "$stubs/$name" ]; then
    echo "ABORT: $name does not resolve to its stub" >&2
    exit 1
  fi
done

checks=0
failures=0

# The settings a case can override in front of its expect call.
qs=up
replies=-
hyprlock_from=99
hyprlock_ms=500
hyprlock_exit=0
bar_state=""
qs_list='[{"pid":42}]'
real_time=0

# expect <name> <expected log> [script args]: runs the script with the settings above.
expect() {
  local name=$1 expected=$2 out code
  shift 2
  run_case "$script" "$@"
  out=$(cat "$log")
  checks=$((checks + 1))
  if [ "$out" != "$expected" ] || [ "$code" -ne 0 ]; then
    failures=$((failures + 1))
    printf 'FAIL %s: exit %s\n--- expected\n%s\n--- got\n%s\n' "$name" "$code" "$expected" "$out" >&2
  fi
}

# run_case <script> [args]: sets $code.
run_case() {
  local target=$1
  shift
  : >"$log"
  echo 0 >"$work/ipc-calls"
  echo 0 >"$work/pidof-calls"
  echo 0 >"$work/pgrep-calls"
  echo 1700000000000000000 >"$work/clock"
  rm -f "$work/hyprlock-at"
  echo "$EPOCHREALTIME" >"$work/started-at"
  env -i PATH="$PATH" HOME="$home" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/runtime" LOG="$log" WORK="$work" \
    QS="$qs" REPLIES="$replies" HYPRLOCK_FROM="$hyprlock_from" HYPRLOCK_MS="$hyprlock_ms" HYPRLOCK_EXIT="$hyprlock_exit" \
    BAR_STATE="$bar_state" QS_LIST="$qs_list" REAL_TIME="$real_time" REAL_SLEEP="$real_sleep" REAL_TIMEOUT="$real_timeout" \
    bash "$target" "$@" </dev/null >/dev/null 2>&1
  code=$?
}

lines() { printf '%s\n' "$@"; }
ask='ipc call lock lock'
state='ipc call lock state'
wait_step='sleep [0.25]'
handoff='ipc call lock handoff'
restart=$(lines 'restart-bar.sh [stop]' 'restart-bar.sh [start]')
hyprlock_only='hyprlock --immediate-render --no-fade-in'
# Every fallback tells the bar before hyprlock starts.
hyprlock=$(lines "$handoff" "$hyprlock_only")
clear_flag='lock-flag [clear]'

hyprlock_from=1 expect "hyprlock already running: nothing" ""
qs=down expect "no bar: hyprlock" "$hyprlock"

for reply in locked secure; do
  replies=$reply expect "bar replies $reply: done" "$ask"
done
replies=locked expect "--auto asks for an auto lock" "ipc call lock lock_auto" --auto
replies=error expect "bar replies anything else: hyprlock" "$(lines "$ask" "$hyprlock")"
# A handed-off bar's lock guards nothing once its hyprlock exited, so it gets a fresh one, under the same guards.
replies=handed-off expect "bar replies handed-off: hyprlock" "$(lines "$ask" "$hyprlock")"
replies=handed-off hyprlock_from=2 expect "bar replies handed-off while hyprlock runs: nothing" "$ask"

# The bar accepted and the lock is on its way.
for reply in ok pending; do
  replies="$reply secure" expect "$reply, then secure" "$(lines "$ask" "$state")"
done
replies="ok pending secure" expect "waits while pending" "$(lines "$ask" "$state" "$wait_step" "$state")"
replies="ok - secure" expect "waits through a missed answer" "$(lines "$ask" "$state" "$wait_step" "$state")"
for reply in unlocked failed; do
  replies="ok $reply" expect "ok, then $reply: hyprlock" "$(lines "$ask" "$state" "$hyprlock")"
done
replies="ok pending failed" expect "pending, then failed: hyprlock" "$(lines "$ask" "$state" "$wait_step" "$state" "$hyprlock")"
polls=()
for _ in {1..24}; do polls+=("$state" "$wait_step"); done
# The wait ends in hyprlock unless the bar confirmed: a bar frozen in its backdrop capture answers pending, then nothing.
replies="ok pending" expect "pending to the end: hyprlock" "$(lines "$ask" "${polls[@]}" "$hyprlock")"

# The bar did not answer in time: it may be busy taking the lock, so its state decides. A hyprlock started over a bar
# that is locking replaces the bar's lock, and the bar then reads "secure" forever.
replies="- locked" expect "no answer, then locked" "$(lines "$ask" "$state")"
replies="- pending secure" expect "no answer, then pending and secure" "$(lines "$ask" "$state" "$wait_step" "$state")"
replies="- unlocked" expect "no answer, then unlocked: hyprlock" "$(lines "$ask" "$state" "$hyprlock")"
replies="- - secure" expect "slow answer, then secure: no hyprlock" "$(lines "$ask" "$state" "$wait_step" "$state")"
replies="-" expect "no answer at all: hyprlock after 2 silent polls" "$(lines "$ask" "$state" "$wait_step" "$state" "$hyprlock")"
replies="ok -" expect "ok, then no answer: hyprlock at the end" "$(lines "$ask" "${polls[@]}" "$hyprlock")"
replies="- - pending -" expect "silence, pending, then silence: hyprlock at the end" \
  "$(lines "$ask" "$state" "$wait_step" "${polls[@]:0:46}" "$hyprlock")"
replies="ok pending -" expect "ok, pending, then silence: hyprlock at the end" "$(lines "$ask" "${polls[@]}" "$hyprlock")"

# qs ipc prints its errors ("No instance found", "Target not found.") on stdout: anything but the lock's own words is a
# bar that cannot lock.
replies="- Target_not_found" expect "no answer, then an error text: hyprlock" "$(lines "$ask" "$state" "$hyprlock")"
replies="ok Target_not_found" expect "ok, then an error text: hyprlock" "$(lines "$ask" "$state" "$hyprlock")"

# A bar that exits before Hyprland confirms its lock (pending covers the backdrop capture, before the lock request).
qs="up up down" replies="- pending -" expect "no answer, pending, then the bar exits: hyprlock" \
  "$(lines "$ask" "$state" "$wait_step" "$state" "$hyprlock")"

# The hung-bar fallback must start inside logind's 5s sleep delay, which hypridle's before_sleep lock runs under.
real_time=1 replies=hang expect "hung bar, real time: hyprlock after 2 silent polls" \
  "$(lines "$ask" "$state" "$wait_step" "$state" "$hyprlock")"
read -r started <"$work/started-at"
fell_back=$started
[ -f "$work/hyprlock-at" ] && read -r fell_back <"$work/hyprlock-at"
elapsed_ms=$(((${fell_back/./} - ${started/./}) / 1000))
checks=$((checks + 1))
if [ ! -f "$work/hyprlock-at" ] || [ "$elapsed_ms" -ge 5000 ]; then
  failures=$((failures + 1))
  echo "FAIL hung bar: hyprlock started after ${elapsed_ms} ms, not under 5000" >&2
else
  echo "hung bar: hyprlock after ${elapsed_ms} ms"
fi

# Only one hyprlock.
exec 8>"$work/runtime/qs-hyprlock.lock"
flock -n 8
qs=down expect "another fallback holds the lock file: nothing" ""
exec 8>&-
qs=down hyprlock_from=2 expect "hyprlock started meanwhile: nothing" ""

# A hyprlock that held the lock for over 1s and exited 0 ended in a real unlock: only then is a bar still reading
# handed-off restarted, which drops its dead lock. Anything else leaves the session to Hyprland and the bar locked. No
# case may send anything that unlocks: the exact logs leave no room for it.
qs=down hyprlock_ms=1500 replies=handed-off expect "a long hyprlock clears the flag, then restarts a handed-off bar" \
  "$(lines "$hyprlock" "$clear_flag" "$state" 'lock-flag [restart-bar]')"
for reply in - secure unlocked pending; do
  qs=down hyprlock_ms=1500 replies=$reply expect "a long hyprlock with the bar at '$reply': no restart" \
    "$(lines "$hyprlock" "$clear_flag" "$state")"
done
qs=down hyprlock_ms=1500 hyprlock_exit=1 replies=handed-off expect "a failed hyprlock restarts nothing" "$hyprlock"
qs=down hyprlock_ms=1500 hyprlock_exit=crash replies=handed-off expect "a crashed hyprlock restarts nothing" "$hyprlock"
qs=down hyprlock_ms=500 replies=handed-off expect "a hyprlock under 1s never held the lock: no restart" "$hyprlock"
replies="ok handed-off" expect "handed-off while waiting counts as locked" "$(lines "$ask" "$state")"

# lock-flag hyprlock <qs pid>: the bar's own fallback. It reaches that bar by pid, not through qs-ipc.
flag_file=$work/runtime/qs-session-locked
bar_handoff='qs [ipc] [--pid] [42] [call] [lock] [handoff]'
bar_state_call='qs [ipc] [--pid] [42] [call] [lock] [state]'
list_call='qs [list] [--json] [--any-display]'
flag_expect() {
  local name=$1 expected=$2 flag_left=$3 out left=no
  shift 3
  echo "sig 42" >"$flag_file"
  run_case "$real_flag_script" "$@"
  out=$(cat "$log")
  [ -e "$flag_file" ] && left=yes
  checks=$((checks + 1))
  if [ "$out" != "$expected" ] || [ "$code" -ne 0 ] || [ "$left" != "$flag_left" ]; then
    failures=$((failures + 1))
    printf 'FAIL lock-flag %s: exit %s, flag left: %s\n--- expected\n%s\n--- got\n%s\n' "$name" "$code" "$left" "$expected" "$out" >&2
  fi
}
hyprlock_ms=1500 bar_state=handed-off flag_expect "long hyprlock, bar handed-off: restart" \
  "$(lines "$bar_handoff" "$hyprlock_only" "$list_call" "$bar_state_call" "$restart")" no hyprlock 42
for answer in "" secure unlocked; do
  hyprlock_ms=1500 bar_state=$answer flag_expect "long hyprlock, bar at '$answer': no restart" \
    "$(lines "$bar_handoff" "$hyprlock_only" "$list_call" "$bar_state_call")" no hyprlock 42
done
# A test bar (`qs -n -p <dir>`) is not in `qs list`, so restart-bar.sh would leave it running and start a second bar.
hyprlock_ms=1500 bar_state=handed-off qs_list='[{"pid":7}]' flag_expect "long hyprlock, handed-off test bar: no restart" \
  "$(lines "$bar_handoff" "$hyprlock_only" "$list_call" \
    "logger [-t] [lock-flag] [bar 42 is not a default-config bar, so restart-bar.sh cannot restart it; left handed-off]")" \
  no hyprlock 42
qs_list="No running instances" bar_state=handed-off flag_expect "restart-bar, no default bar: nothing" \
  "$(lines "$list_call" "logger [-t] [lock-flag] [no default-config bar reads handed-off; nothing restarted]")" yes restart-bar
qs_list='[{"pid":42}]' bar_state=handed-off flag_expect "restart-bar, default bar handed-off: restart" \
  "$(lines "$list_call" "$bar_state_call" "$restart")" yes restart-bar
qs_list='[{"pid":42}]' bar_state=secure flag_expect "restart-bar, default bar secure: nothing" \
  "$(lines "$list_call" "$bar_state_call" "logger [-t] [lock-flag] [no default-config bar reads handed-off; nothing restarted]")" \
  yes restart-bar
hyprlock_ms=1500 hyprlock_exit=1 bar_state=handed-off flag_expect "failed hyprlock: no restart" \
  "$(lines "$bar_handoff" "$hyprlock_only")" yes hyprlock 42
hyprlock_ms=1500 hyprlock_exit=crash bar_state=handed-off flag_expect "crashed hyprlock: no restart" \
  "$(lines "$bar_handoff" "$hyprlock_only")" yes hyprlock 42
hyprlock_ms=500 bar_state=handed-off flag_expect "short hyprlock: no restart" "$(lines "$bar_handoff" "$hyprlock_only")" yes hyprlock 42
hyprlock_ms=1500 bar_state=handed-off flag_expect "no bar pid: no ipc, no restart" "$hyprlock_only" no hyprlock
hyprlock_from=1 flag_expect "hyprlock already running: nothing" "" yes hyprlock 42

echo "$((checks - failures))/$checks passed"
exit $((failures ? 1 : 0))
