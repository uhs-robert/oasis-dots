#!/usr/bin/env bash
# Tests scripts/lock-screen.sh against a fake qs-ipc and stubs: the Quickshell lock first, hyprlock when the bar is not
# running, does not answer, cannot lock or is stale. Also quickshell's scripts/lock-flag: the check a starting bar runs,
# the Hyprland lock query behind it, and the hyprlock run that restarts the bar afterwards. Sleep is fake, so only the
# real-time cases wait (about 4s and 3s).
# An unstubbed run locks the owner's screen, so PATH holds the stubs and a few named tools and nothing else, and the
# test aborts before its first case if a dangerous command resolves anywhere else.
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
script=$here/../.config/hypr/scripts/lock-screen.sh
real_flag_script=$here/../../quickshell/.config/quickshell/scripts/lock-flag
work=$(mktemp -d) || exit 1
sleepers=()
trap 'kill "${sleepers[@]}" 2>/dev/null; rm -rf "$work"' EXIT
stubs=$work/stubs
tools=$work/tools
home=$work/home
ipc=$home/.config/hypr/scripts/qs-ipc
flag_script=$home/.config/quickshell/scripts/lock-flag
restart_bar=$home/.config/hypr/scripts/restart-bar.sh
log=$work/log
mkdir -p "$stubs" "$tools" "${ipc%/*}" "${flag_script%/*}" "$work/runtime"

for tool in bash cat env flock jq rm seq tail; do
  ln -s "$(type -P "$tool")" "$tools/$tool" || exit 1
done
real_sleep=$(type -P sleep)
real_timeout=$(type -P timeout)
real_mv=$(type -P mv)
# Stand-ins for running hyprlocks, told apart by their environment like real ones: one on this Hyprland, one in a
# shadow, one in a nested Hyprland with the same bare WAYLAND_DISPLAY, and one with no signature.
env -i HYPRLAND_INSTANCE_SIGNATURE=sig WAYLAND_DISPLAY=wayland-1 "$real_sleep" 300 &
ours=$!
env -i HYPRLAND_INSTANCE_SIGNATURE=shadow-sig WAYLAND_DISPLAY=/tmp/shadow/wayland-1 "$real_sleep" 300 &
theirs=$!
env -i HYPRLAND_INSTANCE_SIGNATURE=nested-sig WAYLAND_DISPLAY=wayland-1 "$real_sleep" 300 &
nested=$!
env -i WAYLAND_DISPLAY=wayland-1 "$real_sleep" 300 &
by_display=$!
sleepers=("$ours" "$theirs" "$nested" "$by_display")

cat >"$work/logger" <<'STUB'
#!/usr/bin/env bash
printf -v args ' [%s]' "$@"
echo "${0##*/}$args" >>"$LOG"
STUB
for name in pkill systemctl hypridle systemd-inhibit setsid powerprofilesctl loginctl logger; do
  ln -s "$work/logger" "$stubs/$name"
done
# The lock-flag lock-screen.sh calls: $COMPOSITOR_STATUS answers compositor-locked (0 locked, 1 not locked, 2 cannot
# tell, after $COMPOSITOR_SLEEP real seconds, the 3s limit of the real one), and hyprlock-running answers like the pidof stub, unlogged. Its hyprlock run is timed by the real-time case.
cat >"$flag_script" <<'STUB'
#!/usr/bin/env bash
[ "$1" = hyprlock-running ] && exec pidof hyprlock >/dev/null
printf -v args ' [%s]' "$@"
echo "${0##*/}$args" >>"$LOG"
[ "$1" = hyprlock ] && echo "$EPOCHREALTIME" >"$WORK/hyprlock-at"
[ "$1" = compositor-locked ] && [ -n "${COMPOSITOR_SLEEP:-}" ] && "$REAL_SLEEP" "$COMPOSITOR_SLEEP"
[ "$1" = compositor-locked ] && exit "$COMPOSITOR_STATUS"
exit 0
STUB
# $LOCK_DURING_RESTART names a lock-flag to run as a second lock request while the bar is down.
cat >"$restart_bar" <<'STUB'
#!/usr/bin/env bash
printf -v args ' [%s]' "$@"
echo "${0##*/}$args" >>"$LOG"
if [ "$1" = stop ] && [ -n "${LOCK_DURING_RESTART:-}" ]; then
  LOCK_DURING_RESTART='' QS_LIST='' bash "$LOCK_DURING_RESTART" hyprlock
fi
exit 0
STUB
# The real lock-flag asks Hyprland through this: $HYPRCTL_STATUS fails it, $HYPRCTL_SLEEP makes it slow, else it
# prints $HYPRCTL_JSON.
cat >"$stubs/hyprctl" <<'STUB'
#!/usr/bin/env bash
printf -v args ' [%s]' "$@"
echo "hyprctl$args" >>"$LOG"
[ -z "${HYPRCTL_SLEEP:-}" ] || "$REAL_SLEEP" "$HYPRCTL_SLEEP"
[ "${HYPRCTL_STATUS:-0}" = 0 ] || exit "$HYPRCTL_STATUS"
printf '%s\n' "$HYPRCTL_JSON"
STUB
# lock-flag reaches its bar by pid; $BAR_STATE is that bar's answer to `lock state`, $QS_LIST the default-config bars
# `qs list` shows (restart-bar.sh restarts only those).
# lock-screen.sh asks `qs list --all` whether any bar runs: each such call takes the next word of $QS ("up" lists a
# bar, "down" prints the notice an empty list gives) and is not logged. A bar that restarted itself after a crash is
# `quickshell` with no arguments, so no process named `qs` exists in any case, and the pgrep stub below says so.
cat >"$stubs/qs" <<'STUB'
#!/usr/bin/env bash
if [ "$1" = list ] && [[ " $* " == *" --all "* ]]; then
  [ -z "${QS_HANG:-}" ] || "$REAL_SLEEP" 5
  [ -z "${QS_LIST_DELAY:-}" ] || "$REAL_SLEEP" "$QS_LIST_DELAY"
  [ "$("$WORK/next-word" bar-up "$QS")" = up ] && echo '[{"pid":42}]' || echo "No running instances."
  exit 0
fi
printf -v args ' [%s]' "$@"
echo "qs$args" >>"$LOG"
[ "${*: -1}" = state ] && "$WORK/next-word" bar-state "$BAR_STATE"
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
[ "$word" = - ] || echo "$word"
STUB

# Each call takes the next word of $REPLIES, and the last word repeats. "-" is a bar that does not answer in time,
# "hang" one that really hangs (for the timing case).
cat >"$ipc" <<'STUB'
#!/usr/bin/env bash
[ "${TIME_LIMITED:-}" = 1 ] || echo "no time limit" >>"$LOG"
echo "ipc $*" >>"$LOG"
[ -z "${IPC_DELAY:-}" ] || "$REAL_SLEEP" "$IPC_DELAY"
read -r call <"$WORK/ipc-calls"
echo $((call + 1)) >"$WORK/ipc-calls"
read -ra replies <<<"$REPLIES"
last=$((${#replies[@]} - 1))
reply=${replies[call < last ? call : last]}
[ "$reply" = - ] && exit 124
[ "$reply" = hang ] && exec "$REAL_SLEEP" 5
echo "$reply"
STUB
# The real limits would cut off the fakes on a loaded machine: 1s for the bar, 3s for hyprctl.
cat >"$stubs/timeout" <<'STUB'
#!/usr/bin/env bash
limit=1
[ "${2##*/}" = hyprctl ] && limit=3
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
# No process is named `qs` and any pgrep is a wrong way to find the bar: it would also match a crash report window
# (`quickshell`) or a `qs log` follower.
cat >"$stubs/pgrep" <<'STUB'
#!/usr/bin/env bash
echo "unexpected: pgrep $*" >>"$LOG"
exit 1
STUB
# hyprlock counts as running from call number $HYPRLOCK_FROM on, as the processes $HYPRLOCK_PIDS.
cat >"$stubs/pidof" <<'STUB'
#!/usr/bin/env bash
[ "$*" = hyprlock ] || echo "unexpected: pidof $*" >>"$LOG"
read -r call <"$WORK/pidof-calls"
echo $((call + 1)) >"$WORK/pidof-calls"
[ $((call + 1)) -ge "$HYPRLOCK_FROM" ] || exit 1
echo "$HYPRLOCK_PIDS"
STUB
# HYPRLOCK_EXIT=crash ends it with SIGSEGV.
cat >"$stubs/hyprlock" <<'STUB'
#!/usr/bin/env bash
echo "hyprlock $*" >>"$LOG"
[ -n "${HYPRLOCK_HOLD:-}" ] && "$REAL_SLEEP" "$HYPRLOCK_HOLD"
# HYPRLOCK_READY: signal that the lock file is held, then stay until HYPRLOCK_RELEASE exists (at most 10 s).
if [ -n "${HYPRLOCK_READY:-}" ]; then
  : >"$HYPRLOCK_READY"
  for _ in $(seq 100); do
    [ -e "$HYPRLOCK_RELEASE" ] && break
    "$REAL_SLEEP" 0.1
  done
fi
[ "$HYPRLOCK_EXIT" = crash ] && kill -SEGV $$
exit "$HYPRLOCK_EXIT"
STUB
chmod +x "$work/logger" "$work/next-word" "$ipc" "$flag_script" "$restart_bar" "$stubs"/*

PATH=$stubs:$tools
hash -r

for name in pgrep pkill systemctl hypridle systemd-inhibit setsid powerprofilesctl hyprctl hyprlock qs loginctl logger sleep timeout pidof; do
  if [ "$(type -P "$name")" != "$stubs/$name" ] || [ ! -x "$stubs/$name" ]; then
    echo "ABORT: $name does not resolve to its stub" >&2
    exit 1
  fi
done

checks=0
failures=0

lock_json='[{"name":"A","solitaryBlockedBy":["LOCK"]},{"name":"B","solitaryBlockedBy":["LOCK"]}]'
unlocked_json='[{"name":"A","solitaryBlockedBy":["WINDOWED","CANDIDATE"]},{"name":"B","solitaryBlockedBy":[]}]'

# The settings a case can override in front of its expect call.
qs=up
replies=-
hyprlock_from=99
hyprlock_exit=0
bar_state=unlocked
qs_list='[{"pid":42}]'
real_time=0
compositor_status=0
hyprctl_status=0
hyprctl_json=$unlocked_json
hyprlock_pids=$ours
hypr_sig=sig

# expect <name> <expected log> [script args]: runs the script with the settings above.
expect() {
  local name=$1 expected=$2 out
  shift 2
  run_case "$script" "$@"
  out=$(cat "$log")
  checks=$((checks + 1))
  if [ "$out" != "$expected" ] || [ "$code" -ne 0 ]; then
    failures=$((failures + 1))
    printf 'FAIL %s: exit %s\n--- expected\n%s\n--- got\n%s\n' "$name" "$code" "$expected" "$out" >&2
  fi
}

# run_case <script> [args]: sets $code; stdout goes to $work/stdout.
run_case() {
  local target=$1
  shift
  : >"$log"
  echo 0 >"$work/ipc-calls"
  echo 0 >"$work/pidof-calls"
  echo 0 >"$work/pgrep-calls"
  rm -f "$work"/count-* "$work/hyprlock-at"
  echo "$EPOCHREALTIME" >"$work/started-at"
  env -i PATH="$PATH" HOME="$home" XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/runtime" LOG="$log" WORK="$work" \
    QS="$qs" REPLIES="$replies" HYPRLOCK_FROM="$hyprlock_from" HYPRLOCK_EXIT="$hyprlock_exit" HYPRLAND_INSTANCE_SIGNATURE="$hypr_sig" \
    WAYLAND_DISPLAY=wayland-1 HYPRLOCK_PIDS="$hyprlock_pids" \
    COMPOSITOR_STATUS="$compositor_status" COMPOSITOR_SLEEP="${compositor_sleep:-}" IPC_DELAY="${ipc_delay:-}" HYPRCTL_STATUS="$hyprctl_status" HYPRCTL_JSON="$hyprctl_json" HYPRCTL_SLEEP="${hyprctl_sleep:-}" \
    BAR_STATE="$bar_state" HYPRLOCK_HOLD="${hyprlock_hold:-}" QS_LIST="$qs_list" QS_HANG="${qs_hang:-}" QS_LIST_DELAY="${qs_list_delay:-}" REAL_TIME="$real_time" REAL_SLEEP="$real_sleep" REAL_TIMEOUT="$real_timeout" \
    LOCK_DURING_RESTART="${lock_during_restart:-}" bash "$target" "$@" </dev/null >"$work/stdout" 2>/dev/null
  code=$?
}

lines() { printf '%s\n' "$@"; }
ask='ipc call lock lock'
state='ipc call lock state'
wait_step='sleep [0.25]'
hyprlock='lock-flag [hyprlock]'
compositor='lock-flag [compositor-locked]'
hyprlock_only='hyprlock --immediate-render --no-fade-in'

hyprlock_from=1 expect "hyprlock already running: nothing" ""
qs=down expect "no bar: hyprlock" "$hyprlock"
# A `qs list` that hangs counts as no bar: hyprlock after the 1s limit, not after the hang (5s here, up then).
qs_hang=1 real_time=1 expect "qs list hangs: hyprlock" "$hyprlock"
qs_hang='' real_time=0

# A bar that says it is locked and reads secure is checked against Hyprland (lock-flag compositor-locked). Only a clear
# "no lock" (1) acts: hyprlock locks, and its restart replaces the stale bar.
no_lock_log='logger [-t] [lock-screen] [bar reads secure but Hyprland shows no lock; hyprlock locks]'
replies=locked expect "bar replies locked and reads locked: done, Hyprland not asked" "$(lines "$ask" "$state")"
replies=secure expect "bar secure, Hyprland shows the lock: done" "$(lines "$ask" "$state" "$compositor")"
replies="locked secure" expect "--auto: bar secure, Hyprland shows the lock: done" "$(lines "ipc call lock lock_auto" "$state" "$compositor")" --auto
compositor_status=1 replies="locked secure" expect "stale bar (secure, no lock in Hyprland): hyprlock locks" \
  "$(lines "$ask" "$state" "$compositor" "$no_lock_log" "$hyprlock")"
compositor_status=1 replies="locked secure" expect "stale --auto: hyprlock locks" \
  "$(lines "ipc call lock lock_auto" "$state" "$compositor" "$no_lock_log" "$hyprlock")" --auto
# A lock still pending has no LOCK in Hyprland yet. Never stale, and Hyprland is not even asked.
compositor_status=1 replies="locked pending" expect "bar still pending: left alone, Hyprland not asked" "$(lines "$ask" "$state")"
compositor_status=1 replies="secure unlocked" expect "bar reads unlocked after a locked answer: left alone" "$(lines "$ask" "$state")"
# A silent bar cannot vouch for its lock, so hyprlock locks; its restart then deals with the bar.
compositor_status=1 replies="locked -" expect "bar silent on lock state: hyprlock" "$(lines "$ask" "$state" "$hyprlock")"
compositor_status=2 replies="locked secure" expect "Hyprland cannot say: bar's answer stands, a journal line" \
  "$(lines "$ask" "$state" "$compositor" 'logger [-t] [lock-screen] [Hyprland could not say whether the session is locked (status 2); bar reads secure, left alone]')"
replies=error expect "bar replies anything else: hyprlock" "$(lines "$ask" "$hyprlock")"
# The state the bar no longer has is an unknown answer like any other.
replies=handed-off expect "bar replies handed-off: hyprlock" "$(lines "$ask" "$hyprlock")"

# The bar accepted and the lock is on its way.
for reply in ok pending; do
  replies="$reply secure" expect "$reply, then secure" "$(lines "$ask" "$state")"
done
replies="ok pending secure" expect "waits while pending" "$(lines "$ask" "$state" "$wait_step" "$state")"
replies="ok - secure" expect "waits through a missed answer" "$(lines "$ask" "$state" "$wait_step" "$state")"
for reply in unlocked failed handed-off; do
  replies="ok $reply" expect "ok, then $reply: hyprlock" "$(lines "$ask" "$state" "$hyprlock")"
done
replies="ok pending failed" expect "pending, then failed: hyprlock" "$(lines "$ask" "$state" "$wait_step" "$state" "$hyprlock")"
polls=()
for _ in {1..24}; do polls+=("$state" "$wait_step"); done
# The wait ends in hyprlock unless the bar confirmed: a bar frozen in its backdrop capture answers pending, then nothing.
replies="ok pending" expect "pending to the end: hyprlock" "$(lines "$ask" "${polls[@]}" "$hyprlock")"

# The bar did not answer in time: it may be busy taking the lock, so its state decides. A hyprlock started over a bar
# that is locking replaces the bar's lock, and the restart after that hyprlock drops the bar's.
replies="- locked" expect "no answer, then locked" "$(lines "$ask" "$state")"
replies="- pending secure" expect "no answer, then pending and secure" "$(lines "$ask" "$state" "$wait_step" "$state")"
replies="- unlocked" expect "no answer, then unlocked: hyprlock" "$(lines "$ask" "$state" "$hyprlock")"
# A secure poll after a lock request that got no answer may come from a stale bar, so Hyprland is asked.
replies="- - secure" expect "slow answer, then secure, Hyprland shows the lock: no hyprlock" \
  "$(lines "$ask" "$state" "$wait_step" "$state" "$state" "$compositor")"
compositor_status=1 replies="- secure" expect "no answer, then secure, Hyprland shows no lock: hyprlock" \
  "$(lines "$ask" "$state" "$state" "$compositor" "$no_lock_log" "$hyprlock")"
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
# A bar restarting when the lock request comes is this case too: down, or up and silent.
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
if [ ! -f "$work/hyprlock-at" ] || [ "$elapsed_ms" -ge 4300 ]; then
  failures=$((failures + 1))
  echo "FAIL hung bar: hyprlock started after ${elapsed_ms} ms, not under 4300" >&2
else
  echo "hung bar: hyprlock after ${elapsed_ms} ms"
fi

# Before sleep, a query that no longer fits the 4s budget is skipped, so hyprlock starts inside logind's 5s delay.
# slow_bar_case <name> <expected log> [args]: times the start of hyprlock into $elapsed_ms.
slow_bar_case() {
  local name=$1
  real_time=1 compositor_status=1 compositor_sleep=3 replies="hang hang secure secure" expect "$@"
  read -r started <"$work/started-at"
  fell_back=$started
  [ -f "$work/hyprlock-at" ] && read -r fell_back <"$work/hyprlock-at"
  elapsed_ms=$(((${fell_back/./} - ${started/./}) / 1000))
  echo "$name: hyprlock after ${elapsed_ms} ms"
}
slow_log=("$ask" "$state" "$wait_step" "$state" "$state")
slow_bar_case "slow bar, slow Hyprland, before sleep: hyprlock without the Hyprland check" \
  "$(lines "ipc call lock lock_auto" "${slow_log[@]:1}" "$hyprlock")" --before-sleep
checks=$((checks + 1))
if [ ! -f "$work/hyprlock-at" ] || [ "$elapsed_ms" -ge 4000 ]; then
  failures=$((failures + 1))
  echo "FAIL before sleep: hyprlock started after ${elapsed_ms} ms, not under 4000" >&2
fi
slow_bar_case "same slow path, plain lock: no budget, Hyprland asked" \
  "$(lines "${slow_log[@]}" "$compositor" "$no_lock_log" "$hyprlock")"
slow_bar_case "same slow path, --auto (idle, lid): no budget, Hyprland asked" \
  "$(lines "ipc call lock lock_auto" "${slow_log[@]:1}" "$compositor" "$no_lock_log" "$hyprlock")" --auto
# A fast bar leaves the whole budget, so the Hyprland check runs before sleep as well.
real_time=1 compositor_status=1 compositor_sleep=3 replies="locked secure" expect "fast bar, slow Hyprland, before sleep: checked as before" \
  "$(lines "ipc call lock lock_auto" "$state" "$compositor" "$no_lock_log" "$hyprlock")" --before-sleep
# deadline_case <name> <script args>: hyprlock is the last call and starts under 4s. The log is not exact: the number of
# polls depends on the machine. $ipc_delay makes each bar call take that long (under its 1s limit).
deadline_case() {
  run_case "$script" "${@:2}"
  read -r started <"$work/started-at"
  fell_back=$started
  [ -f "$work/hyprlock-at" ] && read -r fell_back <"$work/hyprlock-at"
  elapsed_ms=$(((${fell_back/./} - ${started/./}) / 1000))
  checks=$((checks + 1))
  if [ ! -f "$work/hyprlock-at" ] || [ "$elapsed_ms" -ge 4000 ] || [ "$(tail -n1 "$log")" != "$hyprlock" ]; then
    failures=$((failures + 1))
    printf 'FAIL %s: hyprlock after %s ms, not under 4000\n--- got\n%s\n' "$1" "$elapsed_ms" "$(cat "$log")" >&2
  else
    echo "$1: hyprlock after ${elapsed_ms} ms"
  fi
}
# A bar that stays pending: the poll loop alone would run to 6s.
real_time=1 replies="ok pending" deadline_case "pending bar, before sleep: poll loop stops at the budget" --before-sleep
# Three slow bar calls (about 3.1s) leave under 1s: the stale check's state query is skipped.
real_time=1 ipc_delay=0.95 replies="- - secure" deadline_case "slow bar, before sleep: stale state query skipped" --before-sleep
# Each poll asks the bar and `qs list`, both slow but under their 1s limits, and the bar stays pending: the fallback must
# still start inside the budget, so an iteration is not admitted unless both fit.
real_time=1 ipc_delay=0.6 qs_list_delay=0.6 replies="ok pending" deadline_case "slow list and slow bar, always pending, before sleep" --before-sleep
qs_list_delay=''

# Without Quickshell's lock-flag there is no bar to restart: hyprlock runs from lock-screen.sh, still only one.
"$real_mv" "$flag_script" "$flag_script.off"
qs=down expect "no lock-flag: hyprlock itself" "$hyprlock_only"
exec 8>"$work/runtime/qs-hyprlock.lock"
flock -n 8
qs=down expect "no lock-flag, another fallback holds the lock file: nothing" ""
exec 8>&-
qs=down hyprlock_from=2 expect "no lock-flag, hyprlock started meanwhile: nothing" ""
"$real_mv" "$flag_script.off" "$flag_script"

# The real lock-flag. flag_expect <name> <expected log> <expected stdout> <args>...
flag_expect() {
  local name=$1 expected=$2 want_out=$3 out
  shift 3
  run_case "$real_flag_script" "$@"
  out=$(cat "$log")
  checks=$((checks + 1))
  if [ "$out" != "$expected" ] || [ "$code" -ne 0 ] || [ "$(cat "$work/stdout")" != "$want_out" ]; then
    failures=$((failures + 1))
    printf 'FAIL lock-flag %s: exit %s, stdout %s\n--- expected\n%s\n--- got\n%s\n' "$name" "$code" "$(cat "$work/stdout")" "$expected" "$out" >&2
  fi
}
hyprctl_call='hyprctl [-j] [monitors]'
bar_state_call='qs [ipc] [--pid] [42] [call] [lock] [state]'
list_call='qs [list] [--json] [--any-display]'
restart=$(lines 'restart-bar.sh [stop]' 'restart-bar.sh [start]')

# check: a starting bar locks again when Hyprland shows the lock, also a dead one, or cannot tell. Never while a hyprlock
# holds the session, whose own script restarts the bar once it exits.
hyprctl_json=$lock_json flag_expect "check, session locked (live or dead lock): relock" "$hyprctl_call" relock check
hyprctl_json=$unlocked_json flag_expect "check, session unlocked: nothing" "$hyprctl_call" "" check
hyprlock_from=1 hyprctl_json=$lock_json flag_expect "check, hyprlock holds the session: nothing, Hyprland not asked" "" "" check
hyprctl_status=1 flag_expect "check, hyprctl fails: relock" "$hyprctl_call" relock check
real_time=1 hyprctl_sleep=5 flag_expect "check, hyprctl hangs: relock after 3s" "$hyprctl_call" relock check
hyprctl_json='[{"name":"A"}]' flag_expect "check, the field is gone: relock" "$hyprctl_call" relock check
# Only a hyprlock on this Hyprland counts: a shadow's does not stop the relock.
hyprlock_from=1 hyprlock_pids=$theirs hyprctl_json=$lock_json flag_expect "check, only a shadow's hyprlock runs: relock" "$hyprctl_call" relock check
hyprlock_from=1 hyprlock_pids=$nested hyprctl_json=$lock_json flag_expect "check, a nested Hyprland's hyprlock on wayland-1: relock" "$hyprctl_call" relock check
# A hyprlock that starts while Hyprland is asked is not replaced.
hyprlock_from=2 hyprctl_json=$lock_json flag_expect "check, hyprlock starts during the query: nothing" "$hyprctl_call" "" check

# hyprlock [<qs pid>]: after hyprlock exits the bar restarts unless it reads unlocked. A restart never unlocks, so a
# silent bar restarts too. No case may send anything that unlocks: the exact logs leave no room for it.
bar_state=unlocked flag_expect "hyprlock, bar unlocked after: no restart" \
  "$(lines "$hyprlock_only" "$list_call" "$bar_state_call")" "" hyprlock 42
for answer in secure -; do
  bar_state=$answer flag_expect "hyprlock, bar at '$answer' after: restart" \
    "$(lines "$hyprlock_only" "$list_call" "$bar_state_call" "$restart")" "" hyprlock 42
done
bar_state=secure flag_expect "hyprlock, no pid: the default bar restarts" \
  "$(lines "$hyprlock_only" "$list_call" "$bar_state_call" "$restart")" "" hyprlock
qs_list="No running instances" flag_expect "hyprlock, no bar running: nothing restarted" \
  "$(lines "$hyprlock_only" "$list_call")" "" hyprlock
# A test bar (`qs -n -p <dir>`) is not in `qs list`, so restart-bar.sh would leave it running and start a second bar.
bar_state=secure qs_list='[{"pid":7}]' flag_expect "hyprlock, test bar: no restart, a log line" \
  "$(lines "$hyprlock_only" "$list_call" \
    "logger [-t] [lock-flag] [bar 42 is not a default-config bar, so restart-bar.sh cannot restart it; restart it by hand]")" "" hyprlock 42
# A crash leaves the session locked: a locked bar restarts and its successor locks again. An unlocked bar (the bar's own
# fallback) is left alone, or a bar and a hyprlock that both cannot lock would restart it for good.
for status in 1 crash; do
  code_text=$status
  [ "$status" = crash ] && code_text=139
  exit_log="logger [-t] [lock-flag] [hyprlock exited with status $code_text; the session stays locked]"
  hyprlock_exit=$status bar_state=secure flag_expect "hyprlock status $code_text, bar secure: restart" \
    "$(lines "$hyprlock_only" "$exit_log" "$list_call" "$bar_state_call" "$restart")" "" hyprlock 42
  # Crashed before it locked: Hyprland shows no lock, nothing to do.
  hyprlock_exit=$status bar_state=unlocked flag_expect "hyprlock status $code_text, bar unlocked, no LOCK: nothing" \
    "$(lines "$hyprlock_only" "$exit_log" "$list_call" "$bar_state_call" "$hyprctl_call")" "" hyprlock 42
  # Crashed after it locked: one lock request to the unlocked bar, never a restart, so no loop.
  for json in "$lock_json" '[{"name":"A"}]'; do
    hyprlock_exit=$status bar_state=unlocked hyprctl_json=$json flag_expect "hyprlock status $code_text, bar unlocked, Hyprland $json: one lock request" \
      "$(lines "$hyprlock_only" "$exit_log" "$list_call" "$bar_state_call" "$hyprctl_call" 'qs [ipc] [--pid] [42] [call] [lock] [lock]')" "" hyprlock 42
  done
done
# A pending bar is taking a fresh lock, and a restart there could lose it before Hyprland shows it.
bar_state=pending flag_expect "hyprlock, bar pending after: no restart, a log line" \
  "$(lines "$hyprlock_only" "$list_call" "$bar_state_call" 'logger [-t] [lock-flag] [bar 42 is pending after hyprlock exited; not restarted]')" "" hyprlock 42
hyprlock_from=1 flag_expect "hyprlock already running: nothing" "" "" hyprlock 42
hyprlock_from=1 hyprlock_pids=$theirs bar_state=unlocked flag_expect "only a shadow's hyprlock runs: hyprlock starts" \
  "$(lines "$hyprlock_only" "$list_call" "$bar_state_call")" "" hyprlock 42
exec 8>"$work/runtime/qs-hyprlock.lock"
flock -n 8
flag_expect "another hyprlock run holds the lock file: nothing" "" "" hyprlock 42
exec 8>&-
# The lock file is released before the restart, so a lock request while the bar is down still gets its hyprlock.
lock_during_restart=$real_flag_script bar_state=secure flag_expect "a lock request during the restart: its own hyprlock" \
  "$(lines "$hyprlock_only" "$list_call" "$bar_state_call" 'restart-bar.sh [stop]' "$hyprlock_only" "$list_call" 'restart-bar.sh [start]')" \
  "" hyprlock 42
# Two lock requests at once (idle lock and the lock key): one hyprlock.
# The first hyprlock holds the lock file until the second request has exited, so the two always overlap.
: >"$log"
echo 0 >"$work/pidof-calls"
rm -f "$work/race-ready" "$work/race-release"
race_run() {
  env -i PATH="$PATH" HOME="$home" XDG_RUNTIME_DIR="$work/runtime" LOG="$log" WORK="$work" HYPRLOCK_FROM=99 HYPRLOCK_EXIT=0 \
    QS_LIST="" REAL_SLEEP="$real_sleep" "$@" bash "$real_flag_script" hyprlock </dev/null >/dev/null 2>&1
}
race_run HYPRLOCK_READY="$work/race-ready" HYPRLOCK_RELEASE="$work/race-release" &
first_pid=$!
for _ in $(seq 100); do
  [ -e "$work/race-ready" ] && break
  "$real_sleep" 0.1
done
[ -e "$work/race-ready" ] || echo "FAIL two lock requests at once: the first hyprlock never signalled ready" >&2
race_run
: >"$work/race-release"
wait "$first_pid"
checks=$((checks + 1))
if [ "$(cat "$log")" != "$(lines "$hyprlock_only" "$list_call")" ]; then
  failures=$((failures + 1))
  printf 'FAIL two lock requests at once: expected one hyprlock\n--- got\n%s\n' "$(cat "$log")" >&2
fi

# hyprlock-running: only a hyprlock whose environment carries this Hyprland's signature.
for c in "ours 0 sig" "theirs 1 sig" "nested 1 sig" "by_display 1 sig" "ours 1 "; do
  read -r who want sig_value <<<"$c"
  hyprlock_from=1 hyprlock_pids=${!who} hypr_sig=$sig_value run_case "$real_flag_script" hyprlock-running
  checks=$((checks + 1))
  [ "$code" = "$want" ] || {
    failures=$((failures + 1))
    echo "FAIL lock-flag hyprlock-running, $who with signature '$sig_value': exit $code (want $want)" >&2
  }
done

# compositor-locked: anything but a clear "no LOCK on a monitor list that carries the field" is exit 2 (cannot tell),
# which callers treat as locked.
# compositor_expect <name> <want exit>
compositor_expect() {
  run_case "$real_flag_script" compositor-locked
  checks=$((checks + 1))
  if [ "$code" -ne "$2" ]; then
    failures=$((failures + 1))
    printf 'FAIL lock-flag compositor-locked %s: exit %s (want %s)\n%s\n' "$1" "$code" "$2" "$(cat "$log")" >&2
  fi
}
hyprctl_json=$lock_json compositor_expect "LOCK on every monitor" 0
hyprctl_json='[{"name":"A","solitaryBlockedBy":["WINDOWED"]},{"name":"B","solitaryBlockedBy":["LOCK"]}]' compositor_expect "LOCK on one monitor" 0
hyprctl_json=$unlocked_json compositor_expect "no LOCK" 1
hyprctl_status=1 compositor_expect "hyprctl fails" 2
hyprctl_json="" compositor_expect "hyprctl prints nothing" 2
hyprctl_json='[]' compositor_expect "no monitors" 2
hyprctl_json='not json' compositor_expect "hyprctl prints garbage" 2
hyprctl_json='[{"name":"A"},{"name":"B"}]' compositor_expect "the field is gone" 2
hyprctl_json='[{"name":"A","solitaryBlockedBy":["LOCK"]},{"name":"B"}]' compositor_expect "the field is gone on one monitor" 2
# A field that changes type must not read as "not locked": a jq runtime error is not a "no".
for odd in '4' 'null' '{"LOCK":true}' '"LOCK"' 'true'; do
  hyprctl_json="[{\"name\":\"A\",\"solitaryBlockedBy\":$odd}]" compositor_expect "field is $odd" 2
  hyprctl_json="[{\"name\":\"A\",\"solitaryBlockedBy\":[\"LOCK\"]},{\"name\":\"B\",\"solitaryBlockedBy\":$odd}]" compositor_expect "field is $odd on one monitor" 2
done
hyprctl_json='{"LOCK":true}' compositor_expect "monitors is an object" 2
hyprctl_json='[4]' compositor_expect "a monitor that is a number" 2
hyprctl_json='[{"name":"A","solitaryBlockedBy":[4,5]}]' compositor_expect "blockers that are numbers" 2
hyprctl_json='[{"name":"A","solitaryBlockedBy":["LOCK",4]}]' compositor_expect "a number among the blockers" 2

echo "$((checks - failures))/$checks passed"
exit $((failures ? 1 : 0))
