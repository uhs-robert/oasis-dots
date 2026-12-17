#!/usr/bin/env bash
# Runs the helper command frame.lua starts for a Quickshell pid (printed by frame_exit_cmd.lua) against real processes
# and a stub hyprctl that logs its arguments and the instance it was started under. Covers a pid that ended before the
# helper started, two helpers for one pid, a missing waitpid or flock, and the instance signature. The helper's
# `sleep` (the grace) is a short stub. Needs lua, flock and waitpid (util-linux).
# shellcheck disable=SC2016,SC2034  # checks are eval strings, and the helper pids are read inside them
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
base="${XDG_RUNTIME_DIR:-}"
[ -n "$base" ] && [ -d "$base" ] && [ -w "$base" ] || base=/tmp
work=$(mktemp -d "$base/df-fexit.XXXXXX") || exit 1
pids=()
cleanup() {
  [ "${#pids[@]}" -gt 0 ] && kill "${pids[@]}" 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT

failures=0
check() {
  if ! eval "$2"; then
    failures=$((failures + 1))
    echo "FAIL $1"
  fi
}

# A PATH of only what the helper uses; the fake processes are started by path.
bin="$work/bin"
mkdir -p "$bin"
real_sleep=$(command -v sleep)
for tool in sh flock waitpid; do
  ln -s "$(command -v "$tool")" "$bin/$tool" || exit 1
done
printf '#!/bin/sh\nexec %s 0.4\n' "$real_sleep" >"$bin/sleep"
cat >"$bin/hyprctl" <<'STUB'
#!/bin/sh
echo "$HYPRLAND_INSTANCE_SIGNATURE $*" >>"$STUB_LOG"
STUB
chmod +x "$bin/sleep" "$bin/hyprctl"
# Stands in for Quickshell; named as the shadow bar's binary is, so no `pgrep -x qs` on the desktop matches it.
ln -s "$real_sleep" "$work/qs-shadow"

# start_helper <case> <pid> [PATH dir]: runs the real command with its own log and instance signature.
start_helper() {
  local name=$1 pid=$2 path=${3:-$bin} command
  command=$(lua "$here/frame_exit_cmd.lua" "$pid") || exit 1
  : >"$work/$name.log"
  env -i PATH="$path" STUB_LOG="$work/$name.log" HYPRLAND_INSTANCE_SIGNATURE="sig-$name" \
    sh -c "$command" >"$work/$name.out" 2>&1 &
  pids+=("$!")
  helper_pid=$!
}
fake() {
  "$work/qs-shadow" 300 &
  pids+=("$!")
  fake_pid=$!
}
calls() { wc -l <"$work/$1.log"; }
# wait_calls <case> <n>: until the case's log has n lines, at most 5 s.
wait_calls() {
  local i
  for i in $(seq 1 50); do
    [ "$(calls "$1")" -ge "$2" ] && return 0
    sleep 0.1
  done
  return 1
}
limited_path() {
  local dir="$work/$1"
  shift
  mkdir -p "$dir"
  for tool in "$@"; do ln -s "$bin/$tool" "$dir/$tool"; done
}

# A live Quickshell killed: one call, on the instance that started the helper.
fake
live=$fake_pid
start_helper killed "$live"
# A pid that ended before the helper started: flock cannot open /proc/<pid> and exits 66, still one call.
fake
ended=$fake_pid
kill -9 "$ended"
wait "$ended" 2>/dev/null
start_helper early "$ended"
# Two helpers for the same pid (a later set, or a config reload that wiped the Lua state): the second ends at once.
fake
twice=$fake_pid
start_helper twice "$twice"
first_helper=$helper_pid
sleep 0.3
start_helper twice_second "$twice"
second_helper=$helper_pid
# No waitpid, and no flock: nothing runs, nothing restores.
limited_path nowait sh sleep flock hyprctl
fake
no_waitpid=$fake_pid
start_helper nowaitpid "$no_waitpid" "$work/nowait"
nowaitpid_helper=$helper_pid
limited_path noflock sh sleep waitpid hyprctl
fake
no_flock=$fake_pid
start_helper noflock "$no_flock" "$work/noflock"
noflock_helper=$helper_pid

sleep 0.3
check "a live Quickshell is waited on, no call yet" '[ "$(calls killed)" = 0 ] && [ "$(calls twice)" = 0 ]'
check "the second helper of a pid ended at once, with no call" \
  '! kill -0 $second_helper 2>/dev/null && [ "$(calls twice_second)" = 0 ]'
kill -9 "$live" "$twice" "$no_waitpid" "$no_flock"
wait_calls killed 1
wait_calls twice 1
wait_calls early 1
sleep 0.8
check "a killed Quickshell restores once" '[ "$(calls killed)" = 1 ]'
check "the call carries the pid and the starting instance" \
  'grep -qx "sig-killed dispatch ScreenFrame.gone($live)" "$work/killed.log"'
check "a pid that ended before the helper started restores once" '[ "$(calls early)" = 1 ]'
check "two helpers for one pid: one call" '[ "$(calls twice)" = 1 ]'
check "the first helper ended after its call" '! kill -0 $first_helper 2>/dev/null'
check "no waitpid: no call, helper ended" '[ "$(calls nowaitpid)" = 0 ] && ! kill -0 $nowaitpid_helper 2>/dev/null'
check "no flock: no call, helper ended" '[ "$(calls noflock)" = 0 ] && ! kill -0 $noflock_helper 2>/dev/null'

if [ "$failures" -eq 0 ]; then
  echo "frame exit watch: all passed"
else
  exit 1
fi
