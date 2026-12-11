#!/usr/bin/env bash
# Checks that a shadow bar never writes the real /var/lib/qs-greeter: its copy of scripts/greeter-data is a stub that
# logs to shim.log. The log line proves the sync fired, so the unchanged files are not a vacuous pass.
# Usage: greeter-stub.sh [<branch>...]   (branches as for `shadow.sh up`; none tests the current worktree)
# Exit 0 pass or skip, 1 fail, 2 another shadow is up (its bar could write the files and spoil the comparison).
set -euo pipefail

shadow="$(dirname "$0")/shadow.sh"
data_dir=/var/lib/qs-greeter
# At most 8 characters, which `up` enforces.
name=gs$((RANDOM % 1000000))
cache_root=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow
# Longer than the 1.5 s debounce in GreeterSync plus the time `up` returns before it.
wait_s=4

if [[ ! -d $data_dir ]]; then
  echo "SKIP  $data_dir is absent, the bar would never call greeter-data"
  exit 0
fi

# `up` copies the owner's greeter.json into the shadow. With sync off the bar never calls greeter-data, so the log
# check below would fail although nothing is wrong. A missing or unreadable file means sync on (the default).
owner_greeter=${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/greeter.json
if [[ -f $owner_greeter ]] && jq -e '.sync == false' "$owner_greeter" >/dev/null 2>&1; then
  echo "SKIP  login sync is off in $owner_greeter, so the shadow's bar never calls greeter-data"
  exit 0
fi

# `status <name>` prints "<name>: up, ..." for a running shadow. Ask per shadow dir: a bare `status` stops at a dir
# whose name is too long (such a dir is a leftover, `up` refuses names over 8 characters), hiding the ones after it.
busy=()
for dir in "$cache_root"/*/; do
  [[ -d $dir ]] || continue
  other=$(basename "$dir")
  [[ $other == bin || ${#other} -gt 8 ]] && continue
  state=$("$shadow" status "$other" 2>&1 | head -1 || true)
  [[ $state == "$other: down"* ]] || busy+=("$other")
done
if ((${#busy[@]} > 0)); then
  echo "FAIL  other shadows are up or unreadable (${busy[*]}); stop them and rerun" >&2
  exit 2
fi

snapshot() {
  local file
  for file in "$data_dir"/greeter.json "$data_dir"/theme.json "$data_dir"/faces/* "$data_dir"/music.*; do
    [[ -e $file ]] && stat -c '%n %i %Y' "$file"
  done
  return 0
}

# A failed `down` fails the test and shows its output; an earlier failure keeps its own exit status.
cleanup() {
  local status=$? out
  trap - EXIT
  if ! out=$("$shadow" down "$name" 2>&1); then
    echo "FAIL  shadow.sh down $name failed:" >&2
    echo "$out" >&2
    ((status != 0)) || status=1
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

before=$(snapshot)
"$shadow" up "$name" "$@" >/dev/null
sleep "$wait_s"
log=$cache_root/$name/logs/shim.log
after=$(snapshot)

failures=0
if grep -q 'greeter-data' "$log" 2>/dev/null; then
  echo "PASS  the stub logged a greeter-data call"
else
  echo "FAIL  no greeter-data line in $log (the sync never fired, or the stub is missing)"
  failures=$((failures + 1))
fi
if [[ $before == "$after" ]]; then
  echo "PASS  $data_dir files unchanged (inode and mtime)"
else
  echo "FAIL  $data_dir changed"
  diff <(echo "$before") <(echo "$after") || true
  failures=$((failures + 1))
fi
echo "before:"
echo "$before"
echo "after:"
echo "$after"
((failures == 0))
