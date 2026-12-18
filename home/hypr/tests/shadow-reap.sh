#!/usr/bin/env bash
# Tests the idle teardown of shadow runs (#2021) with fake run folders and plain sleep processes, so no compositor is
# involved: `reap` leaves a run with a live owner or a fresh lease alone, tears down one whose owners are gone and which
# has idled, tears down any run idle for hours, adopts a run that has no lease, skips a run another command holds the
# lock of, and carries on after one run fails to tear down. A command that names a run records its owner and renews its
# lease, a sweep does not, and the voxtype stub leaves with its parent. Runs from a temp dir; the repo's `git status`
# must not differ afterwards.
# shellcheck disable=SC2154 # the sourced script assigns name, base, runtime and root
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
checkout_root=$(git -C "$here" rev-parse --show-toplevel) || exit 1
work=$(mktemp -d)
failures=0
before=$(git -C "$checkout_root" status --porcelain)
fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

export XDG_CACHE_HOME=$work/cache
cd "$work" || exit 1
# shellcheck source=/dev/null # the shadow script, sourced for its functions only
source "$checkout_root/.claude/skills/shadow/shadow.sh"
set +e +o pipefail

# The real shadow_pids reads every /proc/*/environ; the sessions in the .sid files are what teardown must stop here.
# A stray is a sleep a test registers for one run; it counts only while alive, as the real scan would find it.
stray_pid=''
stray_for=''
shadow_pids() { [[ $name == "$stray_for" && -n $stray_pid ]] && kill -0 "$stray_pid" 2>/dev/null && echo "$stray_pid"; }
real_teardown=$(declare -f teardown)
eval "real_$real_teardown"
teardown() {
  [[ $name == bad* ]] && die "teardown refused"
  real_teardown
}

# Names stay at 8 characters or fewer.
run_id=$((RANDOM % 1000))
spawned=()
cleanup() {
  ((${#spawned[@]} == 0)) || kill "${spawned[@]}" 2>/dev/null
  local n
  for n in "$root"/*/; do
    [[ -d $n ]] || continue
    set_name "$(basename "$n")" 2>/dev/null && rm -rf "$runtime"
  done
  rm -rf "$work"
}
trap cleanup EXIT

# A fake run: a folder with a lease aged $2 seconds, owners from $3 (a stamp list), and a process in its own session
# that carries the run's runtime dir, as a real shadow process does.
make_run() {
  local n=$1 age=$2 owner=$3
  touch_lease=0 set_name "$n"
  mkdir -p "$base" "$runtime"
  if [[ $age != none ]]; then
    touch -d "@$(($(date +%s) - age))" "$base/lease"
  fi
  [[ -z $owner ]] || echo "$owner" >"$base/owners"
  env XDG_RUNTIME_DIR="$runtime" setsid sleep 300 &
  spawned+=("$!")
  echo "$!" >"$base/qs.sid"
  last_pid=$!
}
alive() { kill -0 "$1" 2>/dev/null; }
settle() { sleep 0.2; }

sleep 300 &
live_owner=$!
spawned+=("$live_owner")
live_stamp=$(proc_stamp "$live_owner")
sleep 0.05 &
dead_owner=$!
dead_stamp=$(proc_stamp "$dead_owner")
wait "$dead_owner"

[[ -n $live_stamp ]] || fail "no stamp for a live process"
owner_alive "$live_stamp" || fail "a live owner reads as gone"
owner_alive "$dead_stamp" && fail "a dead owner reads as alive"
owner_alive "$live_owner 1" && fail "a recycled pid (other start time) reads as alive"

reap || fail "reap with no run folder failed"

make_run "k$run_id" 600 "$live_stamp"
kept_pid=$last_pid
make_run "f$run_id" 30 "$dead_stamp"
fresh_pid=$last_pid
make_run "d$run_id" 600 "$dead_stamp"
dead_pid=$last_pid
make_run "o$run_id" 18000 "$live_stamp"
old_pid=$last_pid
make_run "l$run_id" none ""
legacy_pid=$last_pid
make_run "u$run_id" 600 ""
unowned_pid=$last_pid
make_run "bad$run_id" 600 "$dead_stamp"
bad_pid=$last_pid
make_run "z$run_id" 600 "$dead_stamp"
zdead_pid=$last_pid

# A run another command holds the lock of (an `up` in progress).
make_run "y$run_id" 600 "$dead_stamp"
busy_pid=$last_pid
flock "$root/y$run_id.lock" sleep 5 &
spawned+=("$!")
sleep 0.2

out=$(reap 2>&1)
settle
alive "$kept_pid" && [[ -d $root/k$run_id ]] || fail "a run with a live owner was reaped"
alive "$fresh_pid" || fail "a run with a fresh lease was reaped"
alive "$dead_pid" && fail "a run with no live owner and an idle lease survived"
[[ -d $root/d$run_id ]] && fail "the reaped run's folder is still there"
alive "$old_pid" && fail "a run idle for hours survived its live owner"
alive "$unowned_pid" || fail "a run with a lease but no recorded owners was reaped by the idle rule"
alive "$legacy_pid" || fail "a run from before leases was reaped"
[[ -f $root/l$run_id/lease ]] || fail "a run from before leases was not given a lease"
alive "$bad_pid" || fail "the run whose teardown refuses lost its process anyway"
[[ -d $root/bad$run_id ]] || fail "a failed teardown still removed the run's folder"
grep -q "could not reap 'bad$run_id'" <<<"$out" || fail "a failed teardown was not reported: $out"
alive "$zdead_pid" && fail "the sweep stopped after one run failed to tear down"
alive "$busy_pid" || fail "a run whose lock another command holds was reaped"

# A command that names a run records its owner and renews the lease; a sweep of all runs does not.
lease_before=$(stat -c %Y "$root/k$run_id/lease")
sleep 1.1
status >/dev/null 2>&1
[[ $(stat -c %Y "$root/k$run_id/lease") == "$lease_before" ]] || fail "status of all renewed a lease"
set_name "k$run_id"
[[ $(stat -c %Y "$base/lease") -gt $lease_before ]] || fail "naming a run did not renew its lease"
[[ -s $base/owners ]] || fail "naming a run recorded no owner"
owner_stamp_cached='' record_use
[[ $(sort -u "$base/owners" | wc -l) == "$(wc -l <"$base/owners")" ]] || fail "an owner was recorded twice"

# The nearest claude above the script is the owner, not the shell between. A copy of bash named claude keeps its comm
# (a shell script that execs would lose it), and a second command after the inner shell keeps it from exec-ing away.
mkdir "$work/bin"
cp "$(command -v bash)" "$work/bin/claude"
shadow_script=$checkout_root/.claude/skills/shadow/shadow.sh
claude_out=$(
  # shellcheck disable=SC2016 # the inner shells expand it
  SHADOW_SCRIPT=$shadow_script "$work/bin/claude" -c 'bash -c '\''source "$SHADOW_SCRIPT"; owner_stamp'\''; echo "claude $$"'
)
claude_pid=${claude_out##*claude }
[[ ${claude_out%%$'\n'*} == "$claude_pid "* ]] || fail "owner is not the claude process $claude_pid: $claude_out"
# Outside any claude: reparented to init or a subreaper, so the owner is the parent shell, whatever it is.
SHADOW_SCRIPT=$shadow_script NO_CLAUDE_OUT=$work/no-claude.out setsid -f bash -c 'source "$SHADOW_SCRIPT"; echo "$PPID $(owner_stamp)" >"$NO_CLAUDE_OUT"'
for _ in $(seq 40); do
  [[ -s $work/no-claude.out ]] && break
  sleep 0.05
done
read -r ppid_seen stamp_pid _ <"$work/no-claude.out"
[[ -n $ppid_seen && $ppid_seen == "$stamp_pid" ]] || fail "without claude the owner is not the parent: $(cat "$work/no-claude.out")"

# A launched daemon does not keep the name's lock; `up` and `down` hold it, and a command naming a run waits for it.
touch_lease=0 set_name "k$run_id"
(
  exec 9>"$root/$name.lock"
  flock -n 9 || exit 1
  launch sleep 30 &
  echo $! >"$work/launched.pid"
  sleep 0.3
  exec 9>&-
  flock -n "$root/$name.lock" true
) || fail "a launched daemon holds the lock fd"
kill "$(<"$work/launched.pid")" 2>/dev/null
(
  hold_lock
  flock -n "$root/$name.lock" true && exit 1
  exit 0
) || fail "hold_lock does not hold the lock"
flock "$root/$name.lock" sleep 2 &
spawned+=("$!")
sleep 0.2
started=$(now_ms)
down "k$run_id" --keep >/dev/null 2>&1
(($(now_ms) - started >= 1000)) || fail "down did not wait for the lock another command held"
# `down` ran in this shell, so it still holds the lock; a real command ends there.
exec 9>&-
# shellcheck disable=SC2034 # read by set_name and record_use
lock_held=0
# shellcheck disable=SC2034 # read by set_name
touch_lease=1
mkdir -p "$base"
touch -d '-10 sec' "$base/lease"
flock "$root/$name.lock" sleep 2 &
spawned+=("$!")
sleep 0.2
started=$(now_ms)
set_name "k$run_id"
(($(now_ms) - started >= 1000)) || fail "naming a run did not wait for the lock a reap holds"
[[ $(($(date +%s) - $(stat -c %Y "$base/lease"))) -lt 5 ]] || fail "the lease was not renewed after the lock freed"

# Naming a run the old script started renews its lease but creates no owners file.
make_run "n$run_id" 600 ""
set_name "n$run_id"
[[ -e $base/owners ]] && fail "naming an old run created its owners file"
[[ $(($(date +%s) - $(stat -c %Y "$base/lease"))) -lt 60 ]] || fail "naming an old run did not renew its lease"

# A folder with no process left (down --keep, a failed up) is kept however long it idles.
touch_lease=0 set_name "v$run_id"
mkdir -p "$base/logs"
echo "$dead_stamp" >"$base/owners"
touch -d "@$(($(date +%s) - 100000))" "$base/lease"
reap
[[ -d $base/logs ]] || fail "a kept folder with no process was reaped"

# A teardown that died halfway (its session files gone, a stray left, or a test bar left) is retried; a folder marked
# kept stays even with an old lease.
make_bare() {
  touch_lease=0 set_name "$1"
  mkdir -p "$base/logs" "$runtime"
  echo "$dead_stamp" >"$base/owners"
  touch -d "@$(($(date +%s) - 600))" "$base/lease"
}
make_bare "s$run_id"
sleep 300 &
stray_pid=$!
spawned+=("$stray_pid")
stray_for="s$run_id"
make_bare "t$run_id"
echo "shadow-t$run_id" >"$base/test-bar"
test_bar=$work/fake-test-bar
printf '#!/bin/sh\necho "$@" >>"%s"\n' "$work/test-bar.calls" >"$test_bar"
chmod +x "$test_bar"
make_bare "q$run_id"
: >"$base/kept"
touch -d "@$(($(date +%s) - 100000))" "$base/lease"
reap >/dev/null 2>&1
alive "$stray_pid" && fail "a run with a stray process and no session file was not retried"
[[ -d $root/s$run_id ]] && fail "the partly torn-down run's folder is still there"
grep -qx "remove shadow-t$run_id" "$work/test-bar.calls" 2>/dev/null || fail "a leftover test bar was not removed on the next pass"
[[ -d $root/t$run_id ]] && fail "the run with a leftover test bar is still there"
[[ -d $root/q$run_id/logs ]] || fail "a folder marked kept was reaped"
stray_for=''

# status of a named run renews its lease before the sweep judges it.
make_run "w$run_id" 600 "$dead_stamp"
w_pid=$last_pid
status "w$run_id" >/dev/null 2>&1
alive "$w_pid" || fail "status <name> reaped the run it was asked about"

# The voxtype stub is one process that follows the state file and ends with its parent.
mkdir -p "$work/vox"
state_dir=$work/vox
: >"$state_dir/voxtype-state"
echo recording >>"$state_dir/voxtype-state"
XDG_RUNTIME_DIR=$state_dir SHADOW_SHIM_LOG=$work/vox/shim.log \
  sh -c 'python3 "$1" status --follow >"$2" & echo $! >"$3"; wait' _ \
  "$checkout_root/.claude/skills/shadow/fake_voxtype.py" "$work/vox/out" "$work/vox/pid" &
parent=$!
for _ in $(seq 40); do
  [[ -s $work/vox/pid && -s $work/vox/out ]] && break
  sleep 0.05
done
stub_pid=$(<"$work/vox/pid")
echo idle >>"$state_dir/voxtype-state"
for _ in $(seq 40); do
  [[ $(wc -l <"$work/vox/out") -ge 2 ]] && break
  sleep 0.05
done
[[ $(head -n1 "$work/vox/out") == '{"alt":"recording","class":"recording","tooltip":""}' ]] || fail "stub's first line: $(head -n1 "$work/vox/out")"
[[ $(sed -n 2p "$work/vox/out") == '{"alt":"idle","class":"idle","tooltip":""}' ]] || fail "stub did not follow the state file"
[[ $(pgrep -P "$parent" | wc -l) == 1 ]] || fail "the stub is more than one process"
kill -9 "$parent"
wait "$parent" 2>/dev/null
for _ in $(seq 60); do
  alive "$stub_pid" || break
  sleep 0.05
done
alive "$stub_pid" && {
  fail "the voxtype stub outlived its parent"
  kill "$stub_pid"
}

if [[ $(git -C "$checkout_root" status --porcelain) != "$before" ]]; then fail "the repo's git status changed"; fi
if ((failures)); then
  echo "shadow-reap: $failures failed" >&2
  exit 1
fi
echo "shadow-reap: ok"
