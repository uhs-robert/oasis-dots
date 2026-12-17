#!/usr/bin/env bash
# Tests which `qs -n` instance scripts/qs-ipc takes for the bar, against a stub pgrep and a stub qs that records its
# arguments. Throwaway instances under /tmp, under the agent folder and under TMPDIR are skipped. The real pgrep, qs and
# the bar are never touched.
set -u
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
qs_ipc=$here/../.config/hypr/scripts/qs-ipc
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0
fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

mkdir "$work/bin"
cat >"$work/bin/pgrep" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$PGREP_LINES"
STUB
cat >"$work/bin/qs" <<'STUB'
#!/usr/bin/env bash
echo "$*" >"$QS_CALL"
STUB
chmod +x "$work/bin/pgrep" "$work/bin/qs"

# expect <label> <pid the bar must have> <pgrep lines> [env assignments...]: the home is /home/tester, a path nothing uses, with no TMPDIR
# and no XDG_CACHE_HOME unless the assignments set them.
expect() {
  local label=$1 want=$2 lines=$3
  shift 3
  rm -f "$work/call"
  env -u TMPDIR -u XDG_CACHE_HOME HOME=/home/tester PATH="$work/bin:$PATH" PGREP_LINES="$lines" QS_CALL="$work/call" "$@" \
    bash "$qs_ipc" call sound play click
  local got
  got=$(<"$work/call")
  [[ $got == "ipc --pid $want call sound play click" ]] || fail "$label: got '$got', want pid $want"
}

agent_dir=/home/tester/.cache/agent-tmp
bar="100 /usr/bin/qs -n"

# The owner's own call: no TMPDIR, so only the folder names tell a throwaway from the bar.
expect "owner call, throwaway in the agent folder" 100 "$bar
200 qs -n -p $agent_dir/render/shell.qml"
expect "owner call, throwaway in /tmp" 100 "$bar
200 qs -n -p /tmp/render/shell.qml"
expect "owner call, XDG_CACHE_HOME moves the agent folder" 100 "$bar
200 qs -n -p /home/xdg/agent-tmp/r/shell.qml" XDG_CACHE_HOME="/home/xdg"

# An agent's call: TMPDIR is the agent folder, and a throwaway in /tmp is still no bar.
expect "agent call, throwaway in /tmp" 100 "$bar
200 qs -n -p /tmp/render/shell.qml" TMPDIR="$agent_dir"
expect "agent call, throwaway in TMPDIR" 100 "$bar
200 qs -n -p $agent_dir/render/shell.qml" TMPDIR="$agent_dir"
expect "another TMPDIR" 100 "$bar
200 qs -n -p /elsewhere/render/shell.qml" TMPDIR=/elsewhere

# The real bar is found whatever else runs, also as the newest instance.
expect "the bar is the newest" 300 "200 qs -n -p /tmp/r/shell.qml
300 qs -n -p /home/tester/.config/quickshell/shell.qml"

# Folder names are plain text: the dot of /a.b is no wildcard, so /aXb is another folder.
expect "TMPDIR with a dot" 300 "100 qs -n -p /a.b/r/shell.qml
300 qs -n -p /aXb/r/shell.qml" TMPDIR=/a.b

# A TMPDIR of only slashes skips nothing more than /tmp: it must not hide the bar.
expect "TMPDIR is /" 100 "100 qs -n -p /home/tester/.config/quickshell/shell.qml" TMPDIR=/

if [[ $failures -gt 0 ]]; then
  echo "qs-ipc: $failures failed" >&2
  exit 1
fi
echo "qs-ipc: ok"
