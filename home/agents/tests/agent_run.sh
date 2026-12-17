#!/usr/bin/env bash
# Tests .local/bin/agent-run through shims like the ones agent-shims writes, against a stub systemd-run and stub agents on a PATH
# with no system folders, so the real systemd-run and any installed agent stay out of it. A fake cgroup file and a
# fake runtime dir stand in for /proc/self/cgroup and the user manager's socket.
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
package=$here/..
launcher=$package/.local/bin/agent-run
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
shims=$work/shims
failures=0

fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

# Only the tools agent-run and the stubs call, so a missing stub cannot fall through to a real program.
mkdir "$work/tools" "$work/stubs" "$work/agents" "$work/cwd" "$work/runtime" "$work/runtime/systemd"
timeout_bin=$(command -v timeout)
for tool in bash env id mkdir rmdir chmod; do
  ln -s "$(command -v "$tool")" "$work/tools/$tool"
done

# Records its arguments, then runs what follows `--` in this process, as `systemd-run --scope` does.
# STUB_SCOPE_FAIL makes it refuse every scope, as a user manager that rejects the unit does.
cat >"$work/stubs/systemd-run" <<'STUB'
#!/usr/bin/env bash
[[ -n ${STUB_SCOPE_FAIL:-} ]] && exit 1
printf '%s\n' "$@" >"$SCOPE_LOG"
# Like the real one, it expands $VAR in the command unless told not to; here it fails loudly instead.
if [[ " $* " != *" --expand-environment=no "* && $* == *'$'* ]]; then echo "stub: would expand \$ in arguments" >&2; exit 99; fi
while [[ $# -gt 0 && $1 != -- ]]; do shift; done
shift
exec "$@"
STUB
# Prints its own path, working directory and arguments, then exits with AGENT_EXIT.
cat >"$work/agents/claude" <<'STUB'
#!/usr/bin/env bash
printf 'real %s\n' "$0"
printf 'cwd %s\n' "$PWD"
printf 'tmpdir %s\n' "${TMPDIR-unset}"
printf 'arg %s\n' "$@"
exit "${AGENT_EXIT:-0}"
STUB
chmod +x "$work/stubs/systemd-run" "$work/agents/claude"
# aider has a shim but no real program, as after an uninstall that agent-shims has not caught up with yet.
mkdir "$shims"
ln -s "$launcher" "$shims/claude"
ln -s "$launcher" "$shims/aider"
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$work/runtime/systemd/private"

echo '0::/user.slice/user-1000.slice/user@1000.service/tmux-spawn-1.scope' >"$work/outside"
echo '0::/user.slice/user-1000.slice/user@1000.service/agents.slice/run-r1.scope' >"$work/inside"

# run <cgroup file> <runtime dir> <PATH> <shim> [args...]: runs the shim from $work/cwd, setting $out, $err and $status.
run() {
  local cgroup=$1 runtime=$2 path=$3 shim=$4
  shift 4
  rm -f "$work/scope.log"
  out=$(
    cd "$work/cwd" &&
      AGENT_RUN_CGROUP_FILE=$cgroup XDG_RUNTIME_DIR=$runtime SCOPE_LOG=$work/scope.log PATH=$path \
        "$timeout_bin" 10 "$shim" "$@" 2>"$work/err"
  )
  status=$?
  err=$(cat "$work/err")
}

full_path="$shims:$work/stubs:$work/agents:$work/tools"
# Every run keeps the agent folder inside $work, so no test touches the real ~/.cache.
export XDG_CACHE_HOME=$work/cache
unset TMPDIR
agent_tmp=$work/cache/agent-tmp
want_out="real $work/agents/claude
cwd $work/cwd
tmpdir $agent_tmp
arg a b
arg c"

# Outside the slice: one scope through systemd-run, with the arguments, working directory and exit code kept.
AGENT_EXIT=3 run "$work/outside" "$work/runtime" "$full_path" "$shims/claude" "a b" c
[[ $status == 3 ]] || fail "scope: exit $status, want 3 ($err)"
[[ $out == "$want_out" ]] || fail "scope: output '$out'"
want_scope="--user
--scope
--slice=agents.slice
--quiet
--collect
--expand-environment=no
-p
OOMPolicy=continue
--
$work/agents/claude
a b
c"
[[ $(cat "$work/scope.log" 2>/dev/null) == "$want_scope" ]] || fail "scope: systemd-run got '$(cat "$work/scope.log" 2>/dev/null)'"

# A literal ${VAR} in a prompt reaches the agent unexpanded.
# shellcheck disable=SC2016 # the dollar signs are the literal text under test
run "$work/outside" "$work/runtime" "$full_path" "$shims/claude" 'Explain ${HOME} and $USER'
# shellcheck disable=SC2016 # literal text again
[[ $status == 0 && $out == *'arg Explain ${HOME} and $USER'* ]] || fail "literal dollar: exit $status, output '$out' ($err)"

# AGENT_RUN_SLICE names another slice.
AGENT_RUN_SLICE=test.slice run "$work/outside" "$work/runtime" "$full_path" "$shims/claude"
grep -qx -- '--slice=test.slice' "$work/scope.log" 2>/dev/null || fail "slice override: no --slice=test.slice"

# Already in the slice (Claude starting Codex): the real program directly, no new scope.
AGENT_EXIT=4 run "$work/inside" "$work/runtime" "$full_path" "$shims/claude" "a b" c
[[ $status == 4 && $out == "$want_out" ]] || fail "in slice: exit $status, output '$out'"
[[ ! -e "$work/scope.log" ]] || fail "in slice: systemd-run ran"

# The user manager refuses the scope: the real program still runs, uncapped, with its own exit code.
STUB_SCOPE_FAIL=1 AGENT_EXIT=1 run "$work/outside" "$work/runtime" "$full_path" "$shims/claude" "a b" c
[[ $status == 1 && $out == "$want_out" ]] || fail "scope refused: exit $status, output '$out' ($err)"

# No systemd-run on PATH, or no user manager: the real program runs uncapped.
AGENT_EXIT=5 run "$work/outside" "$work/runtime" "$shims:$work/agents:$work/tools" "$shims/claude" "a b" c
[[ $status == 5 && $out == "$want_out" ]] || fail "no systemd-run: exit $status, output '$out' ($err)"
AGENT_EXIT=6 run "$work/outside" "$work/cwd" "$full_path" "$shims/claude" "a b" c
[[ $status == 6 && $out == "$want_out" ]] || fail "no user manager: exit $status, output '$out'"
[[ ! -e "$work/scope.log" ]] || fail "no user manager: systemd-run ran"

# A second shim folder ahead of the agent is skipped too, so the shims never run each other in a loop.
mkdir "$work/more-shims"
ln -s "$launcher" "$work/more-shims/claude"
run "$work/inside" "$work/runtime" "$shims:$work/more-shims:$work/agents:$work/tools" "$shims/claude"
[[ $status == 0 && $out == "real $work/agents/claude"* ]] || fail "second shim folder: exit $status, output '$out'"

# No real program: exit 127 with a message naming the agent.
run "$work/outside" "$work/runtime" "$full_path" "$shims/aider"
[[ $status == 127 ]] || fail "missing: exit $status, want 127"
[[ $err == "aider: not installed"* ]] || fail "missing: message '$err'"
[[ ! -e "$work/scope.log" ]] || fail "missing: systemd-run ran"

# By its own name it refuses, since it would not know which agent to run.
run "$work/outside" "$work/runtime" "$full_path" "$launcher"
[[ $status == 2 ]] || fail "own name: exit $status, want 2"

# TMPDIR: the agent folder, mode 0700 under any umask, on the scope path and on the direct path alike.
run "$work/outside" "$work/runtime" "$full_path" "$shims/claude"
[[ $out == *"tmpdir $agent_tmp"* ]] || fail "tmpdir scope: output '$out'"
[[ -s $work/scope.log ]] || fail "tmpdir scope: the run did not go through systemd-run"
[[ $(stat -c %a "$agent_tmp") == 700 ]] || fail "tmpdir: mode $(stat -c %a "$agent_tmp"), want 700"
run "$work/inside" "$work/runtime" "$full_path" "$shims/claude"
[[ $out == *"tmpdir $agent_tmp"* && ! -e $work/scope.log ]] || fail "tmpdir direct: output '$out'"

rm -rf "$work/cache"
(umask 000 && run "$work/outside" "$work/runtime" "$full_path" "$shims/claude")
[[ $(stat -c %a "$agent_tmp") == 700 ]] || fail "tmpdir umask 000: mode $(stat -c %a "$agent_tmp"), want 700"

# An own folder with a wrong mode is fixed; a nested agent and a caller TMPDIR end on the same folder.
chmod 755 "$agent_tmp"
TMPDIR=$agent_tmp run "$work/inside" "$work/runtime" "$full_path" "$shims/claude"
[[ $out == *"tmpdir $agent_tmp"* && $(stat -c %a "$agent_tmp") == 700 ]] || fail "tmpdir nested: output '$out', mode $(stat -c %a "$agent_tmp")"
TMPDIR=$work/other run "$work/outside" "$work/runtime" "$full_path" "$shims/claude"
[[ $out == *"tmpdir $agent_tmp"* ]] || fail "tmpdir caller value: output '$out'"

# Each failure starts the agent and leaves TMPDIR as it was (here: unset, or the caller's own).
# expect_untouched <label> <env assignments...>: runs the shim under them.
expect_untouched() {
  local label=$1 want=${TMPDIR-unset}
  shift
  rm -f "$work/scope.log"
  out=$(
    cd "$work/cwd" &&
      env "$@" AGENT_RUN_CGROUP_FILE="$work/outside" XDG_RUNTIME_DIR="$work/runtime" SCOPE_LOG="$work/scope.log" PATH="$full_path" \
        "$timeout_bin" 10 "$shims/claude" 2>"$work/err"
  )
  status=$?
  [[ $status == 0 && $out == *"tmpdir $want"* ]] || fail "$label: exit $status, output '$out' ($(cat "$work/err"))"
}

rm -rf "$work/cache"
mkdir "$work/cache" "$work/home"
: >"$work/cache/agent-tmp"
expect_untouched "file in place" XDG_CACHE_HOME="$work/cache"
rm "$work/cache/agent-tmp"
mkdir "$work/real-folder"
ln -s "$work/real-folder" "$work/cache/agent-tmp"
expect_untouched "symlink in place" XDG_CACHE_HOME="$work/cache"
rm "$work/cache/agent-tmp"
chmod 500 "$work/cache"
expect_untouched "cache not writable" XDG_CACHE_HOME="$work/cache"
chmod 700 "$work/cache"
# A full disk: the folder exists and looks writable, but the probe entry cannot be made.
mkdir "$work/cache/agent-tmp" "$work/full-tools"
for tool in bash env id rmdir chmod; do ln -s "$(command -v "$tool")" "$work/full-tools/$tool"; done
cat >"$work/full-tools/mkdir" <<'STUB'
#!/usr/bin/env bash
[[ $* == *.probe.* ]] && { echo "mkdir: No space left on device" >&2; exit 1; }
exec "$REAL_MKDIR" "$@"
STUB
chmod +x "$work/full-tools/mkdir"
REAL_MKDIR=$(command -v mkdir) full_path="$shims:$work/stubs:$work/agents:$work/full-tools" \
  expect_untouched "full disk" XDG_CACHE_HOME="$work/cache" REAL_MKDIR="$(command -v mkdir)"
expect_untouched "relative XDG_CACHE_HOME" XDG_CACHE_HOME=rel/cache
expect_untouched "no cache and no HOME" -u XDG_CACHE_HOME -u HOME
expect_untouched "relative HOME" -u XDG_CACHE_HOME HOME=rel
# A caller TMPDIR also survives a failure.
TMPDIR=$work/caller expect_untouched "failure keeps the caller TMPDIR" XDG_CACHE_HOME=rel/cache TMPDIR="$work/caller"
# Agents that start together on a missing folder all get it, also the ones whose mkdir loses the race. The stub makes
# the loss certain: it creates the folder itself, then fails like mkdir does on an existing one.
rm -rf "$work/cache" "$work/race-tools"
mkdir "$work/cache" "$work/race-tools"
for tool in bash env id rmdir chmod; do ln -s "$(command -v "$tool")" "$work/race-tools/$tool"; done
cat >"$work/race-tools/mkdir" <<'STUB'
#!/usr/bin/env bash
if [[ ${*: -1} == */agent-tmp && ! -e ${*: -1} ]]; then
  "$REAL_MKDIR" -m 700 -- "${*: -1}"
  echo "mkdir: cannot create directory: File exists" >&2
  exit 1
fi
exec "$REAL_MKDIR" "$@"
STUB
chmod +x "$work/race-tools/mkdir"
race_path="$shims:$work/stubs:$work/agents:$work/race-tools"
out=$(cd "$work/cwd" && XDG_CACHE_HOME=$work/cache REAL_MKDIR=$(command -v mkdir) AGENT_RUN_CGROUP_FILE=$work/inside PATH=$race_path "$timeout_bin" 10 "$shims/claude")
[[ $out == *"tmpdir $agent_tmp"* ]] || fail "lost mkdir race: output '$out'"

# The same with real processes: eight agents at once on a missing folder, five rounds.
for round in 1 2 3 4 5; do
  rm -rf "$work/cache"
  mkdir "$work/cache"
  for n in 1 2 3 4 5 6 7 8; do
    (cd "$work/cwd" && XDG_CACHE_HOME=$work/cache AGENT_RUN_CGROUP_FILE=$work/inside PATH=$full_path \
      "$timeout_bin" 10 "$shims/claude" >"$work/race.$n" 2>&1) &
  done
  wait
  for n in 1 2 3 4 5 6 7 8; do
    grep -qx "tmpdir $agent_tmp" "$work/race.$n" || fail "parallel start $round/$n: $(grep '^tmpdir' "$work/race.$n")"
  done
done

if [[ $failures -gt 0 ]]; then
  echo "agent-run: $failures failed" >&2
  exit 1
fi
echo "agent-run: ok"
