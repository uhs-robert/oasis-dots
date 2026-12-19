#!/usr/bin/env bash
# Drives the lock skin fallback's risky paths in a shadow: the log watcher's start and stop, a swap while checking,
# during the unlock animation and on one of two outputs, error lines from another skin or an earlier lock, and the key
# guards. Prints one `ok` or `FAIL` line per check and exits non-zero on any failure.
#
# Usage: fallback-test.sh [--name SHADOW] [--out DIR] [--keep] [test...]   tests: lifecycle checking unlock monitors
#        other late keys guards dead greeter noisy (default all)
#
# Safety: it locks only the shadow's own nested Hyprland, never the owner's screen, and it never sends Return to a lock,
# because that starts real PAM for the owner's account and wrong tries count towards pam_faillock. The checking state
# and the PAM success come from a test hook (IpcHandler `lock_test`) patched into the shadow's copy of Lock.qml only.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
shadow="$here/../shadow/shadow.sh"
fixture="$here/fixtures/Broken.qml"
name=fbtest out="" keep=0
tests=()
usage="usage: fallback-test.sh [--name SHADOW] [--out DIR] [--keep] [lifecycle|noisy|checking|unlock|monitors|other|late|keys|guards|dead|greeter...]"

while (($# > 0)); do
  case $1 in
  --name) name=${2:?$usage} && shift 2 ;;
  --out) out=${2:?$usage} && shift 2 ;;
  --keep) keep=1 && shift ;;
  -*) echo "$usage" >&2 && exit 2 ;;
  *) tests+=("$1") && shift ;;
  esac
done
((${#tests[@]})) || tests=(lifecycle noisy checking unlock monitors other late keys guards dead greeter)

base=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name
runtime=/tmp/shadow-$UID-$name
qs_dir=$base/qs
log=$base/logs/qs.log
out=${out:-$(mktemp -d "${TMPDIR:-/tmp}/fallback-test-XXXXXX")}
mkdir -p "$out"
failures=0

cleanup() {
  if ((keep)); then
    echo "kept shadow $name" >&2
  else
    "$shadow" down "$name" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

ok() { echo "ok   $*"; }
fail() {
  echo "FAIL $*"
  failures=$((failures + 1))
}
check() {
  local label=$1
  shift
  if "$@"; then ok "$label"; else fail "$label"; fi
}

# Every write goes through here: a path outside the shadow's own config copy and stub dir is refused.
inside_shadow() {
  local real
  real=$(realpath -m "$1")
  [[ $real == "$qs_dir/"* || $real == "$base/shim/"* ]] || {
    echo "fallback-test: refusing to write $real outside $qs_dir and $base/shim" >&2
    exit 3
  }
}

ipc() { "$shadow" ipc "$name" "$@"; }
snap() { ipc lock_test snapshot; }
field() { snap | jq -r "$1"; }
bar_pid() { pgrep -fx ".*/qs-shadow -p $qs_dir" | head -n1; }
watchers() { pgrep -fc "(^|/)tail -n 5000 -f .*/by-pid/$(bar_pid)/log\.log\$" || true; }
log_mark() { wc -l <"$log"; }
log_since() { tail -n +"$(($1 + 1))" "$log" | sed 's/\x1b\[[0-9;]*m//g'; }
count_since() { log_since "$1" | grep -c -- "$2" || true; }
set_mode() { printf '%s\n' "$1" >"$runtime/broken-skin-mode"; }

# wait_for <tenths> <command...>: polls every 0.1 s.
wait_for() {
  local n=$1
  shift
  for ((i = 0; i < n; i++)); do
    "$@" && return 0
    sleep 0.1
  done
  return 1
}

reload_bar() {
  local before
  before=$(grep -c "Configuration Loaded" "$log" || true)
  inside_shadow "$qs_dir/shell.qml"
  echo "// fallback-test reload $(date +%s%N)" >>"$qs_dir/shell.qml"
  wait_for 150 bash -c '(( $(grep -c "Configuration Loaded" "$1" || true) > $2 ))' _ "$log" "$before"
  # IPC handlers register a moment after the load line.
  wait_for 50 bash -c '"$1" ipc "$2" lock_test snapshot 2>/dev/null | jq -e "has(\"locked\")" >/dev/null 2>&1' _ "$shadow" "$name"
}

is_locked() { [[ $(field '.locked and .state == "secure"') == true ]]; }
is_unlocked() { [[ $(field '.locked') == false ]]; }
lock_now() {
  [[ $(ipc lock lock) == ok ]] || return 1
  wait_for 50 is_locked
}
grant_now() { ipc lock_test grant >/dev/null; }
unlock_now() {
  grant_now
  wait_for 60 is_unlocked
}
watchers_are() { [[ $(watchers) == "$1" ]]; }
skin_failed_is() { [[ $(field '.skin_failed') == "$1" ]]; }

install_fixture() {
  inside_shadow "$qs_dir/features/lock/skins/Broken.qml"
  cp "$fixture" "$qs_dir/features/lock/skins/Broken.qml"
  local index=$qs_dir/features/lock/skins/index.json
  inside_shadow "$index"
  jq '. + {broken: {label: "Broken", lock_only: true}}' "$index" >"$index.new" && mv "$index.new" "$index"
  # The shadow's bar would sync its lock style ("broken") into the owner's real /var/lib/qs-greeter.
  inside_shadow "$qs_dir/scripts/greeter-data"
  printf '#!/bin/sh\nexit 0\n' >"$qs_dir/scripts/greeter-data"
  inside_shadow "$qs_dir/features/lock/Lock.qml"
  python3 - "$qs_dir/features/lock/Lock.qml" <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
anchor = '                        root.unlock_ms = typeof ms === "number" ? ms : 0;\n'
assert text.count(anchor) == 1, "Lock.qml: loader anchor not found"
text = text.replace(anchor, anchor + '                        root.test_loaded = Object.assign({}, root.test_loaded, { [String(surface)]: String(screen_loader.source).split("/").pop() });\n')
engage = '        root.clear_skin_failure();\n        root.wake();\n'
assert text.count(engage) == 1, "Lock.qml: engage anchor not found"
text = text.replace(engage, engage + '        root.test_loaded = {};\n')
hook = '''
    // fallback-test hook: shadow copy only.
    property var test_loaded: ({})
    IpcHandler {
        target: "lock_test"
        function snapshot(): string {
            return JSON.stringify({ locked: persist.locked, state: root.state(), granted: root.granted, buffer_length: root.buffer.length, insert: root.insert, pending: root.pending, checking: root.checking, prompt: root.prompt, skin_failed: root.skin_failed, skin_failed_name: root.skin_failed_name, unlock_ms: root.unlock_ms, animate: live_ctx.animate, loaded: root.test_loaded, style: Style.lock_name });
        }
        function grant(): string {
            watchdog.stop();
            root.reset_input();
            root.fail_count = 0;
            root.message = "";
            root.granted = true;
            const delay = live_ctx.animate ? Math.max(0, Math.min(4000, root.unlock_ms)) : 0;
            if (delay === 0) root.finish_unlock();
            else unlock_timer.restart();
            return String(delay);
        }
        function set_checking(on: bool): string {
            root.checking = on;
            return "ok";
        }
        function type(text: string): string {
            root.buffer += text;
            root.insert = true;
            return "ok";
        }
        function set_style(style_name: string): string {
            if (!Style.valid_lock_style(style_name)) return "unknown";
            Style.set_lock_style(style_name);
            return "ok";
        }
    }
}
'''
end = text.rstrip().rfind("}")
text = text[:end] + hook.lstrip("\n")
open(path, "w").write(text)
PY
  reload_bar
}

shot_output() {
  local output=$1 file=$2
  env -i WAYLAND_DISPLAY="$(<"$base/wl-socket")" XDG_RUNTIME_DIR="$runtime" grim -o "$output" "$file"
}

# 1. The watcher starts once per lock and preview and ends with it, also around a reload.
test_lifecycle() {
  local i bad=0 max=0 n
  set_mode none
  for i in $(seq 20); do
    lock_now || { bad=$((bad + 1)) && continue; }
    wait_for 30 watchers_are 1 || bad=$((bad + 1))
    unlock_now || bad=$((bad + 1))
    wait_for 20 watchers_are 0 || bad=$((bad + 1))
  done
  check "lifecycle: 20 locks run one watcher each and none after unlock ($bad misses)" test "$bad" = 0

  bad=0
  set_mode binding
  for i in $(seq 20); do
    lock_now || { bad=$((bad + 1)) && continue; }
    wait_for 30 skin_failed_is true || bad=$((bad + 1))
    wait_for 20 watchers_are 0 || bad=$((bad + 1))
    unlock_now || bad=$((bad + 1))
    wait_for 20 watchers_are 0 || bad=$((bad + 1))
  done
  check "lifecycle: 20 failing locks swap, then run no watcher ($bad misses)" test "$bad" = 0

  bad=0
  set_mode none
  for i in $(seq 10); do
    lock_now || { bad=$((bad + 1)) && continue; }
    wait_for 30 watchers_are 1 || bad=$((bad + 1))
    unlock_now || bad=$((bad + 1))
    # Relock within a second of the unlock.
    lock_now || { bad=$((bad + 1)) && continue; }
    sleep 0.5
    n=$(watchers)
    [[ $n == 1 ]] || bad=$((bad + 1))
    unlock_now || bad=$((bad + 1))
    wait_for 20 watchers_are 0 || bad=$((bad + 1))
  done
  check "lifecycle: 10 quick relocks keep exactly one watcher ($bad misses)" test "$bad" = 0

  bad=0
  for i in $(seq 20); do
    [[ $(ipc lock preview broken) == ok ]] || bad=$((bad + 1))
    wait_for 30 watchers_are 1 || bad=$((bad + 1))
    ipc lock preview_close >/dev/null
    wait_for 20 watchers_are 0 || bad=$((bad + 1))
  done
  check "lifecycle: 20 previews run one watcher each and none after close ($bad misses)" test "$bad" = 0

  local mark
  lock_now || fail "lifecycle: lock before reload"
  wait_for 30 watchers_are 1 || true
  mark=$(log_mark)
  reload_bar &
  local reload_pid=$!
  while kill -0 "$reload_pid" 2>/dev/null; do
    n=$(watchers)
    ((n > max)) && max=$n
    sleep 0.05
  done
  wait "$reload_pid" || fail "lifecycle: bar reload while locked"
  wait_for 30 watchers_are 1 || true
  n=$(watchers)
  ((n > max)) && max=$n
  check "lifecycle: a reload while locked never runs two watchers (max $max, now $n)" test "$max" -le 1 -a "$n" = 1
  check "lifecycle: a reload while locked causes no swap" skin_failed_is false
  check "lifecycle: no swap line after the reload" test "$(count_since "$mark" "showing the generic screen")" = 0
  unlock_now || fail "lifecycle: unlock after reload"
  check "lifecycle: no watcher after the unlock that followed a reload" wait_for 20 watchers_are 0
}

# A skin that logs a lot while it loads still has its load error caught: the watcher's marker must survive the tail.
test_noisy() {
  local mark
  set_mode spam:200
  mark=$(log_mark)
  lock_now || fail "noisy: lock"
  check "noisy: a load error after 200 log lines still swaps" wait_for 50 skin_failed_is true
  check "noisy: one swap line" test "$(count_since "$mark" "Lock: skin Broken.qml failed at runtime")" = 1
  unlock_now || fail "noisy: unlock"
  mark=$(log_mark)
  [[ $(ipc lock preview broken) == ok ]] || fail "noisy: preview opens"
  check "noisy: the preview swaps too" wait_for 50 bash -c '(( $(tail -n +"$(($2 + 1))" "$1" | grep -c "LockPreview: skin Broken.qml failed") == 1 ))' _ "$log" "$mark"
  ipc lock preview_close >/dev/null
}

# 2. A swap while PAM checks keeps the typed state.
test_checking() {
  local mark before after delay
  set_mode timer:4000
  lock_now || fail "checking: lock"
  mark=$(log_mark)
  ipc lock_test type abc >/dev/null
  ipc lock_test set_checking true >/dev/null
  before=$(snap | jq -c '{buffer_length, insert, pending, checking, prompt}')
  wait_for 60 skin_failed_is true || fail "checking: the timer failure never swapped"
  after=$(snap | jq -c '{buffer_length, insert, pending, checking, prompt}')
  check "checking: buffer, INSERT, pending, checking and prompt survive the swap ($after)" test "$before" = "$after"
  check "checking: one swap line" test "$(count_since "$mark" "failed at runtime")" = 1
  check "checking: every screen shows the generic screen" test "$(field '[.loaded[]] | all(. == "LockScreen.qml")')" = true
  shot_output WAYLAND-1 "$out/checking-swap.png" && echo "     shot $out/checking-swap.png"
  ipc lock_test set_checking false >/dev/null
  delay=$(ipc lock_test grant)
  check "checking: a later grant still unlocks (animation $delay ms)" wait_for 60 is_unlocked
  check "checking: the owner is told after unlock" test "$(count_since "$mark" "telling the owner the Broken skin failed")" = 1
}

# 3. A failure right before or right after the grant never stops the unlock.
test_unlock() {
  local i bad=0 swaps=0 mark delay
  set_mode granted
  for i in $(seq 20); do
    lock_now || { bad=$((bad + 1)) && continue; }
    mark=$(log_mark)
    delay=$(ipc lock_test grant)
    sleep 0.3
    [[ $(field '.skin_failed') == false ]] || bad=$((bad + 1))
    wait_for 60 is_unlocked || bad=$((bad + 1))
    (($(count_since "$mark" "failed at runtime") == 0)) || bad=$((bad + 1))
  done
  check "unlock: a failure after the grant never swaps and the lock always opens (animation ${delay:-?} ms, $bad misses)" test "$bad" = 0

  bad=0
  set_mode timer:1200
  for i in $(seq 20); do
    lock_now || { bad=$((bad + 1)) && continue; }
    # Lands the grant on either side of the skin's failure.
    sleep "$(printf '%d.%d' $((RANDOM % 2)) $((RANDOM % 10)))"
    grant_now
    wait_for 60 is_unlocked || bad=$((bad + 1))
    [[ $(field '[.loaded[]] | all(. == "LockScreen.qml" or . == "Broken.qml")') == true ]] || bad=$((bad + 1))
    [[ $(field '.skin_failed') == true ]] && swaps=$((swaps + 1))
  done
  check "unlock: 20 grants racing a failure all unlock ($swaps swapped first, $bad misses)" test "$bad" = 0
}

# 4. A failure on one output swaps both, and moving focus between the two locks is no theft.
test_monitors() {
  local second mark
  "$shadow" hyprctl "$name" output create headless >/dev/null || {
    fail "monitors: the shadow cannot add a second output (fork: do not drop this test)"
    return
  }
  second=$("$shadow" hyprctl "$name" monitors -j | jq -r '[.[].name | select(. != "WAYLAND-1")][0] // empty')
  [[ -n $second ]] || {
    fail "monitors: no second output listed"
    return
  }
  set_mode none
  lock_now || fail "monitors: lock"
  wait_for 30 bash -c '[[ $("$1" ipc "$2" lock_test snapshot | jq ".loaded | length") == 2 ]]' _ "$shadow" "$name" || fail "monitors: two lock surfaces"
  mark=$(log_mark)

  for _ in 1 2 3 4 5; do
    "$shadow" hyprctl "$name" dispatch "hl.dsp.focus({ monitor = '$second' })" >/dev/null 2>&1 || true
    sleep 0.3
    "$shadow" hyprctl "$name" dispatch "hl.dsp.focus({ monitor = 'WAYLAND-1' })" >/dev/null 2>&1 || true
    sleep 0.3
  done
  "$shadow" keys "$name" a
  sleep 0.3
  check "monitors: focus moving between the two locks is no theft (G2)" skin_failed_is false
  check "monitors: no swap line while focus moved" test "$(count_since "$mark" "failed at runtime")" = 0
  unlock_now || fail "monitors: unlock"

  set_mode "screen:$second"
  lock_now || fail "monitors: lock with the failure on $second"
  check "monitors: a failure on $second swaps" wait_for 30 skin_failed_is true
  check "monitors: both outputs show the generic screen ($(snap | jq -c .loaded))" test "$(field '[.loaded[]] | length == 2 and all(. == "LockScreen.qml")')" = true
  sleep 1
  shot_output WAYLAND-1 "$out/monitors-WAYLAND-1.png" && echo "     shot $out/monitors-WAYLAND-1.png"
  shot_output "$second" "$out/monitors-$second.png" && echo "     shot $out/monitors-$second.png"
  unlock_now || fail "monitors: unlock"

  # G2 on an inactive output: the skin there takes focus while WAYLAND-1 holds the keyboard; activating it swaps.
  "$shadow" hyprctl "$name" dispatch "hl.dsp.focus({ monitor = 'WAYLAND-1' })" >/dev/null 2>&1 || true
  set_mode "focus:$second"
  lock_now || fail "monitors: lock with the theft on $second"
  sleep 2
  mark=$(log_mark)
  "$shadow" hyprctl "$name" dispatch "hl.dsp.focus({ monitor = '$second' })" >/dev/null 2>&1 || true
  check "monitors: a theft on an inactive output swaps once it activates (G2)" wait_for 30 skin_failed_is true
  check "monitors: the swap names focus" test "$(count_since "$mark" "failed at runtime (focus taken)")" = 1
  "$shadow" hyprctl "$name" dispatch "hl.dsp.focus({ monitor = 'WAYLAND-1' })" >/dev/null 2>&1 || true
  unlock_now || fail "monitors: unlock after the theft"
  "$shadow" hyprctl "$name" output remove "$second" >/dev/null 2>&1 || true
}

# 5. Another skin's errors: the preview fails while the lock shows a healthy skin, and only the preview swaps.
test_other() {
  local mark
  ipc lock_test set_style goldeneye >/dev/null
  lock_now || fail "other: lock with goldeneye"
  mark=$(log_mark)
  set_mode binding
  [[ $(ipc lock preview broken) == ok ]] || fail "other: preview opens"
  wait_for 50 bash -c '(( $(tail -n +"$(($2 + 1))" "$1" | grep -c "LockPreview: skin Broken.qml failed") == 1 ))' _ "$log" "$mark" || true
  check "other: the preview swaps" test "$(count_since "$mark" "LockPreview: skin Broken.qml failed")" = 1
  check "other: the lock keeps goldeneye" skin_failed_is false
  check "other: the lock logs no swap" test "$(count_since "$mark" "Lock: skin")" = 0
  ipc lock preview_close >/dev/null
  unlock_now || fail "other: unlock"
  ipc lock_test set_style broken >/dev/null

  # A handle_key throw in the preview swaps the preview, never the lock.
  set_mode key_throw
  mark=$(log_mark)
  [[ $(ipc lock preview broken) == ok ]] || fail "other: preview opens for key_throw"
  sleep 1
  "$shadow" keys "$name" a
  sleep 0.5
  check "other: a preview handle_key throw swaps the preview" test "$(count_since "$mark" "LockPreview: skin Broken.qml failed at runtime (handle_key threw)")" = 1
  check "other: and leaves the lock alone" skin_failed_is false
  ipc lock preview_close >/dev/null
}

# 6. Error lines from an ended lock never fail the next one.
test_late() {
  local mark
  set_mode timer:1000
  lock_now || fail "late: first lock"
  sleep 0.5
  mark=$(log_mark)
  grant_now
  wait_for 60 is_unlocked || fail "late: first unlock"
  check "late: the old skin logged its error during the unlock" wait_for 20 bash -c '(( $(tail -n +"$(($2 + 1))" "$1" | grep -c "Broken.qml.*TypeError") >= 1 ))' _ "$log" "$mark"
  check "late: no notification for a lock that never swapped" test "$(count_since "$mark" "telling the owner")" = 0
  set_mode none
  lock_now || fail "late: second lock"
  sleep 2
  check "late: the next lock starts with its skin" skin_failed_is false
  check "late: the old error in the log tail never swaps the next lock" test "$(count_since "$mark" "failed at runtime")" = 0
  unlock_now || fail "late: second unlock"
}

# 7. The key guards (G3): a skin answering true for everything cannot stop `i`, and Backspace stays the host's.
test_keys() {
  set_mode key_all
  lock_now || fail "keys: lock"
  "$shadow" keys "$name" a
  sleep 0.2
  check "keys: a greedy skin consumes a plain letter in NORMAL" test "$(field '.buffer_length')" = 0
  "$shadow" keys "$name" i
  sleep 0.2
  check "keys: i still enters INSERT" test "$(field '.insert')" = true
  "$shadow" keys "$name" bc
  sleep 0.2
  check "keys: INSERT types past the skin" test "$(field '.buffer_length')" = 2
  "$shadow" keys "$name" -k BackSpace
  sleep 0.2
  check "keys: Backspace edits the password" test "$(field '.buffer_length')" = 1
  check "keys: no swap" skin_failed_is false
  shot_output WAYLAND-1 "$out/keys-greedy.png" && echo "     shot $out/keys-greedy.png"
  unlock_now || fail "keys: unlock"
}

# 8. G1 and G2 swap once and keep the buffer.
test_guards() {
  local mark
  set_mode key_throw
  lock_now || fail "guards: lock"
  mark=$(log_mark)
  "$shadow" keys "$name" a
  sleep 0.3
  check "guards: a throwing handle_key swaps (G1)" skin_failed_is true
  check "guards: the key that threw is still typed" test "$(field '.buffer_length')" = 1
  check "guards: one swap line" test "$(count_since "$mark" "failed at runtime (handle_key threw)")" = 1
  unlock_now || fail "guards: unlock"

  set_mode focus
  lock_now || fail "guards: lock for focus"
  mark=$(log_mark)
  check "guards: a skin taking focus swaps (G2)" wait_for 40 skin_failed_is true
  check "guards: the swap names focus" test "$(count_since "$mark" "failed at runtime (focus taken)")" = 1
  "$shadow" keys "$name" xy
  sleep 0.3
  check "guards: keys still reach the password after the theft" test "$(field '.buffer_length')" = 2
  shot_output WAYLAND-1 "$out/guards-focus.png" && echo "     shot $out/guards-focus.png"
  unlock_now || fail "guards: unlock"
}

# A watcher that cannot run (no working `tail` on the bar's PATH) leaves the skin up and never retries.
test_dead() {
  local mark stub=$base/shim/tail
  inside_shadow "$stub"
  printf '#!/bin/sh\nexit 7\n' >"$stub"
  chmod +x "$stub"
  set_mode timer:1500
  mark=$(log_mark)
  lock_now || fail "dead: lock"
  sleep 3
  check "dead: the watcher logs that the log watch is unavailable" test "$(count_since "$mark" "log watch unavailable (7), staying on the skin")" = 1
  check "dead: the skin error swaps nothing" skin_failed_is false
  check "dead: no retry" test "$(count_since "$mark" "SkinWatch Lock start")" = 1
  ipc lock_test type abc >/dev/null
  check "dead: typing still works" test "$(field '.buffer_length')" = 3
  check "dead: the unlock still works" unlock_now
  rm -f "$stub"
}

# 9. The login screen swaps to GreeterSimple, and its watcher ends with it.
test_greeter() {
  local tmp code=0 output
  tmp=$(mktemp -d)
  # No mode file reaches a staged greeter, so the fixture throws while loading: the watcher must start before the screens.
  cp "$fixture" "$tmp/Broken.qml"
  # Its own shadow, never the harness's: derived as skin-walk.sh does.
  local gname=${name:0:7}g
  [[ $gname == "$name" ]] && gname=${name:0:7}h
  output=$("$here/greeter-preview.sh" --name "$gname" --extra-skin "$tmp/Broken.qml" --style broken --check-log --wait 5 --out "$out/greeter-swap.png" 2>&1) || code=$?
  printf '%s\n' "$output" | sed 's/^/     | /'
  check "greeter: --check-log fails on the broken skin" test "$code" != 0
  check "greeter: the greeter swapped to GreeterSimple" grep -q "Greeter: skin Broken.qml failed at runtime" <<<"$output"
  check "greeter: its watcher started" grep -q "SkinWatch Greeter start" <<<"$output"
  local gpid
  gpid=$(sed -n 's/^greeter: qs pid \([0-9]*\)$/\1/p' <<<"$output")
  check "greeter: no watcher left after the greeter exits" bash -c '! pgrep -f "(^|/)tail -n 5000 -f .*/by-pid/$1/log\.log\$" >/dev/null' _ "${gpid:-0}"
  [[ -s $out/greeter-swap.png ]] && echo "     shot $out/greeter-swap.png"
  rm -rf "$tmp"
}

"$shadow" down "$name" >/dev/null 2>&1 || true
"$shadow" up "$name" >&2
install_fixture
# The style list reads index.json a moment after the reload.
wait_for 50 bash -c '[[ $("$1" ipc "$2" lock_test set_style broken) == ok ]]' _ "$shadow" "$name" || {
  echo "fallback-test: the shadow never accepted the broken style" >&2
  exit 1
}
for t in "${tests[@]}"; do
  echo "-- $t"
  "test_$t"
  [[ $(field '.locked') == true ]] && unlock_now
done
check "no watcher left running" watchers_are 0
echo "shots in $out"
if ((failures)); then
  echo "fallback-test: $failures failed"
  exit 1
fi
echo "fallback-test: all passed"
