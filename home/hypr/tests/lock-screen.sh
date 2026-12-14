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
for name in pkill systemctl hypridle systemd-inhibit setsid powerprofilesctl loginctl logger; do
  ln -s "$work/logger" "$stubs/$name"
done
# The lock-flag the script calls: $COMPOSITOR_STATUS answers compositor-locked (0 locked, 1 not locked, 2 cannot tell).
cat >"$flag_script" <<'STUB'
#!/usr/bin/env bash
printf -v args ' [%s]' "$@"
echo "${0##*/}$args" >>"$LOG"
[ "$1" = compositor-locked ] && exit "${COMPOSITOR_STATUS:-0}"
exit 0
STUB
ln -s "$work/logger" "$restart_bar"
# The real lock-flag asks Hyprland through these: $HYPR_LIVE_STATUS fails the signature lookup, $HYPRCTL_STATUS fails
# hyprctl, else it prints $HYPRCTL_JSON.
cat >"$stubs/hypr-live" <<'STUB'
#!/usr/bin/env bash
echo "hypr-live $*" >>"$LOG"
[ "${HYPR_LIVE_STATUS:-0}" = 0 ] || exit "$HYPR_LIVE_STATUS"
echo HYPRLAND_INSTANCE_SIGNATURE=live
echo XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR"
STUB
cat >"$stubs/hyprctl" <<'STUB'
#!/usr/bin/env bash
printf -v args ' [%s]' "$@"
echo "hyprctl$args sig=$HYPRLAND_INSTANCE_SIGNATURE" >>"$LOG"
[ -z "${HYPRCTL_SLEEP:-}" ] || "$REAL_SLEEP" "$HYPRCTL_SLEEP"
[ "${HYPRCTL_STATUS:-0}" = 0 ] || exit "$HYPRCTL_STATUS"
printf '%s\n' "$HYPRCTL_JSON"
STUB
# lock-flag reaches its bar by pid; $BAR_STATE is that bar's answer to `lock state`, $QS_LIST the default-config bars
# `qs list` shows (restart-bar.sh restarts only those).
cat >"$stubs/qs" <<'STUB'
#!/usr/bin/env bash
printf -v args ' [%s]' "$@"
echo "qs$args" >>"$LOG"
[ "${*: -1}" = state ] && "$WORK/next-word" bar-state "$BAR_STATE"
[ "${*: -1}" = handoff ] && "$WORK/next-word" bar-handoff "$HANDOFF_REPLIES"
[ "$1" = list ] && echo "$QS_LIST"
exit 0
STUB
# next-word <counter> <words>: prints the counter's next word of <words>, the last word repeating. "-" prints nothing,
# like a call cut off by its time limit.
cat >"$work/next-word" <<'STUB'
#!/usr/bin/env bash
file="$WORK/count-$1"
call=0
[ -f "$file" ] && read -r call <"$file"
echo $((call + 1)) >"$file"
read -ra words <<<"$2"
last=$((${#words[@]} - 1))
word=${words[call < last ? call : last]}
[ "$word" = hang ] && exec "$REAL_SLEEP" 5
[ "$word" = - ] || echo "$word"
STUB

# Each call takes the next word of $REPLIES, and the last word repeats. "-" is a bar that does not answer in time,
# "hang" one that really hangs (for the timing case).
cat >"$ipc" <<'STUB'
#!/usr/bin/env bash
[ "${TIME_LIMITED:-}" = 1 ] || echo "no time limit" >>"$LOG"
echo "ipc $*" >>"$LOG"
if [ "${*: -1}" = handoff ]; then
  exec "$WORK/next-word" ipc-handoff "$HANDOFF_REPLIES"
fi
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
# The retry of a handoff that got no confirmation may wait a little longer.
[ "${*: -1}" = handoff ] && [ "${2##*/}" = qs-ipc ] && [ "$1" = 0.75 ] && limit=0.75
# The compositor check of lock-flag has its own limits.
case "${2##*/}" in hypr-live | hyprctl) limit=$1 ;; esac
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
[ -n "${HYPRLOCK_HOLD:-}" ] && "$REAL_SLEEP" "$HYPRLOCK_HOLD"
[ "$HYPRLOCK_EXIT" = crash ] && kill -SEGV $$
exit "$HYPRLOCK_EXIT"
STUB
chmod +x "$work/logger" "$work/next-word" "$ipc" "$flag_script" "$stubs"/*

PATH=$stubs:$tools
hash -r

for name in pgrep pkill systemctl hypridle systemd-inhibit setsid powerprofilesctl hyprctl hypr-live hyprlock qs loginctl logger sleep timeout pidof date; do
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
handoff_replies=handed-off
qs_list='[{"pid":42}]'
real_time=0
compositor_status=0
hypr_live_status=0
hyprctl_status=0
hyprctl_json=""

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
  rm -f "$work"/count-*
  echo 1700000000000000000 >"$work/clock"
  rm -f "$work/hyprlock-at"
  echo "$EPOCHREALTIME" >"$work/started-at"
  env -i PATH="$PATH" HOME="$home" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/runtime" LOG="$log" WORK="$work" \
    QS="$qs" REPLIES="$replies" HYPRLOCK_FROM="$hyprlock_from" HYPRLOCK_MS="$hyprlock_ms" HYPRLOCK_EXIT="$hyprlock_exit" HYPRLAND_INSTANCE_SIGNATURE=sig \
    COMPOSITOR_STATUS="$compositor_status" HYPR_LIVE_STATUS="$hypr_live_status" HYPRCTL_STATUS="$hyprctl_status" HYPRCTL_JSON="$hyprctl_json" \
    BAR_STATE="$bar_state" HANDOFF_REPLIES="$handoff_replies" HYPRLOCK_HOLD="${hyprlock_hold:-}" QS_LIST="$qs_list" REAL_TIME="$real_time" REAL_SLEEP="$real_sleep" REAL_TIMEOUT="$real_timeout" \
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
# Both tries of a handoff that got no confirmation, then the log line that names the gap.
handoff_gap_hung="logger [-t] [lock-screen] [handoff got no confirmation (last reply ''); hyprlock starts anyway, the bar may read secure]"

hyprlock_from=1 expect "hyprlock already running: nothing" ""
qs=down expect "no bar: hyprlock" "$hyprlock"

# A bar that says it is locked and reads secure or handed-off is checked against Hyprland (lock-flag compositor-locked).
# Only a clear "no lock" (1) acts: the normal hyprlock fallback, which hands off to the stale bar and locks.
compositor='lock-flag [compositor-locked]'
no_lock_log='logger [-t] [lock-screen] [bar reads secure but Hyprland shows no lock; hyprlock locks]'
replies=locked expect "bar replies locked and reads locked: done, Hyprland not asked" "$(lines "$ask" "$state")"
replies=secure expect "bar secure, Hyprland shows the lock: done" "$(lines "$ask" "$state" "$compositor")"
replies="locked secure" expect "--auto: bar secure, Hyprland shows the lock: done" "$(lines "ipc call lock lock_auto" "$state" "$compositor")" --auto
compositor_status=1 replies="locked secure" expect "stale bar (secure, no lock in Hyprland): hyprlock locks" \
  "$(lines "$ask" "$state" "$compositor" "$no_lock_log" "$handoff" "$hyprlock_only")"
compositor_status=1 replies="locked secure" expect "stale --auto keeps the auto lock request" \
  "$(lines "ipc call lock lock_auto" "$state" "$compositor" "$no_lock_log" "$handoff" "$hyprlock_only")" --auto
# The stale bar's hyprlock unlock restarts it unlocked through the existing path; nothing else clears or writes the flag.
compositor_status=1 hyprlock_ms=1500 replies="locked secure handed-off" expect "stale bar, long hyprlock: flag cleared, bar restarted" \
  "$(lines "$ask" "$state" "$compositor" "$no_lock_log" "$handoff" "$hyprlock_only" "$clear_flag" "$state" 'lock-flag [restart-bar]')"
# Overlap: a lock still pending has no LOCK in Hyprland yet. Never stale, and Hyprland is not even asked.
compositor_status=1 replies="locked pending" expect "bar still pending: left alone, Hyprland not asked" "$(lines "$ask" "$state")"
compositor_status=1 replies="secure unlocked" expect "bar reads unlocked after a locked answer: left alone" "$(lines "$ask" "$state")"
compositor_status=1 replies="locked -" expect "bar silent on lock state: left alone" "$(lines "$ask" "$state")"
compositor_status=2 replies="locked secure" expect "Hyprland cannot say: bar's answer stands, a journal line" \
  "$(lines "$ask" "$state" "$compositor" 'logger [-t] [lock-screen] [Hyprland could not say whether the session is locked (status 2); bar reads secure, left alone]')"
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
real_time=1 replies=hang handoff_replies=hang expect "hung bar, real time: hyprlock after 2 silent polls" \
  "$(lines "$ask" "$state" "$wait_step" "$state" "$handoff" "$handoff_gap_hung" "$hyprlock_only")"
read -r started <"$work/started-at"
fell_back=$started
[ -f "$work/hyprlock-at" ] && read -r fell_back <"$work/hyprlock-at"
elapsed_ms=$(((${fell_back/./} - ${started/./}) / 1000))
checks=$((checks + 1))
if [ ! -f "$work/hyprlock-at" ] || [ "$elapsed_ms" -ge 4300 ]; then
  failures=$((failures + 1))
  echo "FAIL hung bar: hyprlock started after ${elapsed_ms} ms, not under 4300" >&2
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
for reply in secure unlocked pending; do
  qs=down hyprlock_ms=1500 replies=$reply expect "a long hyprlock with the bar at '$reply': no restart" \
    "$(lines "$hyprlock" "$clear_flag" "$state")"
done
# A bar that is slow after the unlock misses a read or two: the gate reads again, and logs when it never hears.
qs=down hyprlock_ms=1500 replies="- - handed-off" expect "a slow lock state in the restart gate: read again, restart" \
  "$(lines "$hyprlock" "$clear_flag" "$state" "$state" "$state" 'lock-flag [restart-bar]')"
qs=down hyprlock_ms=1500 replies="-" expect "a silent bar in the restart gate: 3 reads, a log line, no restart" \
  "$(lines "$hyprlock" "$clear_flag" "$state" "$state" "$state" \
    'logger [-t] [lock-screen] [no lock state from the bar after hyprlock; no restart]')"
# A hyprlock that exits non-zero is no unlock, but its bar still reads handed-off and holds a dead lock object. The
# flag stays, so the restarted bar locks again; the restart never sends an unlock.
for status in 1 crash; do
  code_text=$status
  [ "$status" = crash ] && code_text=139
  gap="logger [-t] [lock-screen] [hyprlock exited with status $code_text; the restarted bar locks again]"
  qs=down hyprlock_ms=1500 hyprlock_exit=$status replies=handed-off expect "hyprlock status $code_text: restart with the lock flag guaranteed" \
    "$(lines "$hyprlock" "$gap" "$state" 'lock-flag [restart-locked]')"
  qs=down hyprlock_ms=1500 hyprlock_exit=$status replies=secure expect "hyprlock status $code_text, bar not handed-off: no restart" \
    "$(lines "$hyprlock" "$gap" "$state")"
done
# A handoff that lands on the retry: the second try is the confirmation, and a fast bar never sees a second one.
qs=down handoff_replies="- handed-off" expect "slow handoff reply, landing on the retry: hyprlock, no log line" \
  "$(lines "$handoff" "$handoff" "$hyprlock_only")"
qs=down handoff_replies="handed-off" expect "handoff confirmed at once: one call" "$hyprlock"
qs=down handoff_replies="unlocked" expect "handoff to a bar that holds no lock: one call" "$hyprlock"
# A handoff that never lands still starts hyprlock, and the log names the gap.
qs=down handoff_replies="-" expect "handoff never lands: hyprlock after 2 tries, a log line" \
  "$(lines "$handoff" "$handoff" "$handoff_gap_hung" "$hyprlock_only")"
qs=down handoff_replies="secure" expect "handoff answered with a wrong state: hyprlock after 2 tries, a log line" \
  "$(lines "$handoff" "$handoff" "logger [-t] [lock-screen] [handoff got no confirmation (last reply 'secure'); hyprlock starts anyway, the bar may read secure]" "$hyprlock_only")"
# Two lock requests at once (idle lock and the lock key): one hyprlock, one handoff.
race_pids=()
: >"$log"
for _ in 1 2; do
  env -i PATH="$PATH" HOME="$home" XDG_RUNTIME_DIR="$work/runtime" LOG="$log" WORK="$work" QS=down REPLIES=- \
    HYPRLOCK_FROM=99 HYPRLOCK_MS=500 HYPRLOCK_EXIT=0 HYPRLOCK_HOLD=0.5 BAR_STATE="" HANDOFF_REPLIES=handed-off \
    QS_LIST="" REAL_TIME=0 REAL_SLEEP="$real_sleep" REAL_TIMEOUT="$real_timeout" bash "$script" </dev/null >/dev/null 2>&1 &
  race_pids+=($!)
done
wait "${race_pids[@]}"
checks=$((checks + 1))
if [ "$(cat "$log")" != "$hyprlock" ]; then
  failures=$((failures + 1))
  printf 'FAIL two lock requests at once: expected one handoff and one hyprlock\n--- got\n%s\n' "$(cat "$log")" >&2
fi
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
  rm -f "$flag_file"
  [ -n "${flag_absent:-}" ] || echo "sig 42" >"$flag_file"
  run_case "$real_flag_script" "$@"
  out=$(cat "$log")
  [ -e "$flag_file" ] && left=yes
  [ -z "${flag_content:-}" ] || [ "$(cat "$flag_file" 2>/dev/null)" = "$flag_content" ] || left="$left (content: $(cat "$flag_file" 2>/dev/null))"
  checks=$((checks + 1))
  if [ "$out" != "$expected" ] || [ "$code" -ne 0 ] || [ "$left" != "$flag_left" ]; then
    failures=$((failures + 1))
    printf 'FAIL lock-flag %s: exit %s, flag left: %s\n--- expected\n%s\n--- got\n%s\n' "$name" "$code" "$left" "$expected" "$out" >&2
  fi
}
hyprlock_ms=1500 bar_state=handed-off flag_expect "long hyprlock, bar handed-off: restart" \
  "$(lines "$bar_handoff" "$hyprlock_only" "$list_call" "$bar_state_call" "$restart")" no hyprlock 42
for answer in secure unlocked; do
  hyprlock_ms=1500 bar_state=$answer flag_expect "long hyprlock, bar at '$answer': no restart" \
    "$(lines "$bar_handoff" "$hyprlock_only" "$list_call" "$bar_state_call")" no hyprlock 42
done
silent_gap='logger [-t] [lock-flag] [bar 42 gave no lock state in 3 reads; no restart]'
hyprlock_ms=1500 bar_state=- flag_expect "long hyprlock, silent bar: 3 reads, a log line, no restart" \
  "$(lines "$bar_handoff" "$hyprlock_only" "$list_call" "$bar_state_call" "$bar_state_call" "$bar_state_call" "$silent_gap")" \
  no hyprlock 42
hyprlock_ms=1500 bar_state="- - handed-off" flag_expect "long hyprlock, slow lock state: read again, restart" \
  "$(lines "$bar_handoff" "$hyprlock_only" "$list_call" "$bar_state_call" "$bar_state_call" "$bar_state_call" "$restart")" \
  no hyprlock 42
# Handoff retry, as in lock-screen.sh.
handoff_gap_flag="logger [-t] [lock-flag] [handoff to bar 42 got no confirmation (last reply ''); hyprlock starts anyway]"
hyprlock_ms=1500 handoff_replies="- handed-off" bar_state=secure flag_expect "slow handoff reply, landing on the retry" \
  "$(lines "$bar_handoff" "$bar_handoff" "$hyprlock_only" "$list_call" "$bar_state_call")" no hyprlock 42
hyprlock_ms=1500 handoff_replies="-" bar_state=secure flag_expect "handoff never lands: hyprlock, a log line" \
  "$(lines "$bar_handoff" "$bar_handoff" "$handoff_gap_flag" "$hyprlock_only" "$list_call" "$bar_state_call")" no hyprlock 42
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
# A non-zero exit restarts a handed-off bar too, with the flag kept so the new bar locks again, and sends no unlock.
for status in 1 crash; do
  code_text=$status
  [ "$status" = crash ] && code_text=139
  exit_gap="logger [-t] [lock-flag] [hyprlock exited with status $code_text; the restarted bar locks again]"
  hyprlock_ms=1500 hyprlock_exit=$status bar_state=handed-off flag_expect "hyprlock status $code_text: restart with the lock flag guaranteed" \
    "$(lines "$bar_handoff" "$hyprlock_only" "$exit_gap" "$list_call" "$bar_state_call" "$restart")" yes hyprlock 42
  # The flag was cleared earlier (the stale-bar case): the restart writes it, so the new bar relocks.
  flag_absent=1 flag_content="sig 42" hyprlock_ms=1500 hyprlock_exit=$status bar_state=handed-off \
    flag_expect "hyprlock status $code_text, flag missing: written before the restart" \
    "$(lines "$bar_handoff" "$hyprlock_only" "$exit_gap" "$list_call" "$bar_state_call" "$restart")" yes hyprlock 42
  hyprlock_ms=1500 hyprlock_exit=$status bar_state=secure flag_expect "hyprlock status $code_text, bar not handed-off: no restart" \
    "$(lines "$bar_handoff" "$hyprlock_only" "$exit_gap" "$list_call" "$bar_state_call")" yes hyprlock 42
done
flag_absent=1 flag_content="sig 42" qs_list='[{"pid":42}]' bar_state=handed-off flag_expect \
  "restart-locked, flag missing: written, restart" "$(lines "$list_call" "$bar_state_call" "$restart")" yes restart-locked
flag_absent=1 qs_list='[{"pid":42}]' bar_state=secure flag_expect "restart-locked, bar not handed-off: no flag written" \
  "$(lines "$list_call" "$bar_state_call" "logger [-t] [lock-flag] [no default-config bar reads handed-off; nothing restarted]")" no restart-locked
hyprlock_ms=500 bar_state=handed-off flag_expect "short hyprlock: no restart" "$(lines "$bar_handoff" "$hyprlock_only")" yes hyprlock 42
hyprlock_ms=1500 bar_state=handed-off flag_expect "no bar pid: no ipc, no restart" "$hyprlock_only" no hyprlock
hyprlock_from=1 flag_expect "hyprlock already running: nothing" "" yes hyprlock 42

# lock-flag compositor-locked / clear-stale: Hyprland's answer decides, through the live signature from hypr-live. Anything
# but a clear "no LOCK on a monitor list that carries the field" is exit 2 (cannot tell), which callers treat as locked.
lock_json='[{"name":"A","solitaryBlockedBy":["LOCK"]},{"name":"B","solitaryBlockedBy":["LOCK"]}]'
unlocked_json='[{"name":"A","solitaryBlockedBy":["WINDOWED","CANDIDATE"]},{"name":"B","solitaryBlockedBy":[]}]'
live_calls=$(lines 'hypr-live --env' 'hyprctl [-j] [monitors] sig=live')
# compositor_expect <name> <want exit> <want flag left> <verb>: runs the real lock-flag with a flag file present.
compositor_expect() {
  local name=$1 want=$2 flag_left=$3 left=no
  rm -f "$flag_file"
  echo "sig 42" >"$flag_file"
  run_case "$real_flag_script" "$4"
  [ -e "$flag_file" ] && left=yes
  checks=$((checks + 1))
  if [ "$code" -ne "$want" ] || [ "$left" != "$flag_left" ]; then
    failures=$((failures + 1))
    printf 'FAIL lock-flag %s %s: exit %s (want %s), flag left: %s (want %s)\n%s\n' "$4" "$name" "$code" "$want" "$left" "$flag_left" "$(cat "$log")" >&2
  fi
}
hyprctl_json=$lock_json compositor_expect "LOCK on every monitor" 0 yes compositor-locked
hyprctl_json='[{"name":"A","solitaryBlockedBy":["WINDOWED"]},{"name":"B","solitaryBlockedBy":["LOCK"]}]' \
  compositor_expect "LOCK on one monitor" 0 yes compositor-locked
hyprctl_json=$unlocked_json compositor_expect "no LOCK" 1 yes compositor-locked
checks=$((checks + 1))
[ "$(cat "$log")" = "$live_calls" ] || {
  failures=$((failures + 1))
  printf 'FAIL lock-flag asks hypr-live, then hyprctl with its signature\n%s\n' "$(cat "$log")" >&2
}
hypr_live_status=1 hyprctl_json=$unlocked_json compositor_expect "no live instance" 2 yes compositor-locked
hyprctl_status=1 compositor_expect "hyprctl fails" 2 yes compositor-locked
hyprctl_json="" compositor_expect "hyprctl prints nothing" 2 yes compositor-locked
hyprctl_json='[]' compositor_expect "no monitors" 2 yes compositor-locked
hyprctl_json='not json' compositor_expect "hyprctl prints garbage" 2 yes compositor-locked
# A Hyprland that dropped the field would read as "no LOCK" and unlock nothing, but would clear the flag of a real lock.
hyprctl_json='[{"name":"A"},{"name":"B"}]' compositor_expect "the field is gone" 2 yes compositor-locked
hyprctl_json='[{"name":"A","solitaryBlockedBy":["LOCK"]},{"name":"B"}]' compositor_expect "the field is gone on one monitor" 2 yes compositor-locked
# A field that changes type must not read as "not locked": a jq runtime error is not a "no".
for odd in '4' 'null' '{"LOCK":true}' '"LOCK"' 'true'; do
  hyprctl_json="[{\"name\":\"A\",\"solitaryBlockedBy\":$odd}]" compositor_expect "field is $odd" 2 yes compositor-locked
  hyprctl_json="[{\"name\":\"A\",\"solitaryBlockedBy\":[\"LOCK\"]},{\"name\":\"B\",\"solitaryBlockedBy\":$odd}]" compositor_expect "field is $odd on one monitor" 2 yes compositor-locked
  hyprctl_json="[{\"name\":\"A\",\"solitaryBlockedBy\":$odd}]" compositor_expect "field is $odd: flag kept" 2 yes clear-stale
done
hyprctl_json='{"LOCK":true}' compositor_expect "monitors is an object" 2 yes compositor-locked
hyprctl_json='[4]' compositor_expect "a monitor that is a number" 2 yes compositor-locked
hyprctl_json='[{"name":"A","solitaryBlockedBy":[4,5]}]' compositor_expect "blockers that are numbers" 2 yes compositor-locked
hyprctl_json='[{"name":"A","solitaryBlockedBy":["LOCK",4]}]' compositor_expect "a number among the blockers" 2 yes compositor-locked
# clear-stale: the flag goes only on the clear "no lock" answer. The race with a lock starting between the check and the
# clear is closed by the bar being stale (it cannot start one) and by the one check deciding the clear; nothing here unlocks.
hyprctl_json=$unlocked_json compositor_expect "no LOCK: flag cleared" 0 no clear-stale
hyprctl_json=$lock_json compositor_expect "LOCK: flag kept, exit 1" 1 yes clear-stale
hypr_live_status=1 compositor_expect "no live instance: flag kept, exit 2" 2 yes clear-stale
hyprctl_status=1 compositor_expect "hyprctl fails: flag kept, exit 2" 2 yes clear-stale
hyprctl_json='[{"name":"A"}]' compositor_expect "the field is gone: flag kept, exit 2" 2 yes clear-stale
# clear-stale takes no qs-hyprlock.lock: a lock-screen.sh fallback running while it checks still starts hyprlock.
env -i PATH="$PATH" HOME="$home" XDG_RUNTIME_DIR="$work/runtime" LOG="$work/bg.log" WORK="$work" HYPRLAND_INSTANCE_SIGNATURE=sig \
  HYPRCTL_JSON="$unlocked_json" HYPRCTL_SLEEP=1 REAL_SLEEP="$real_sleep" bash "$real_flag_script" clear-stale </dev/null >/dev/null 2>&1 &
bg_pid=$!
"$real_sleep" 0.3
qs=down expect "a fallback while clear-stale runs still starts hyprlock" "$hyprlock"
wait "$bg_pid"

echo "$((checks - failures))/$checks passed"
exit $((failures ? 1 : 0))
