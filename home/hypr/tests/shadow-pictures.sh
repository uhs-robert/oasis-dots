#!/usr/bin/env bash
# Tests which shadow `demo/style-pictures.sh` takes down: only one its own `up` brought up, including when a signal
# arrives during `up`. The script runs from a fake checkout whose shadow.sh records its calls, so no shadow or Hyprland
# is involved.
set -u
# Job control, so that a background run has its own process group and does not start with INT ignored.
set -m

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
checkout_root=$(git -C "$here" rev-parse --show-toplevel) || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0
fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

fake=$work/checkout
skill=$fake/.claude/skills/shadow
qs=$fake/home/quickshell/.config/quickshell
mkdir -p "$fake/demo" "$skill" "$qs/theme"
cp "$checkout_root"/demo/{style-pictures,shadow-lib}.sh "$fake/demo/"
cp "$checkout_root/.claude/skills/shadow/is-blank.sh" "$skill/"
echo 'readonly property var order: ["oasis"]' >"$qs/theme/Style.qml"
# `ipc` fails, which ends a run right after a successful `up`.
cat >"$skill/shadow.sh" <<'STUB'
#!/usr/bin/env bash
echo "$1" >>"$CALLS"
case $1 in
status)
  [[ -z ${REAPS:-} ]] || echo "shadow: reaping 'old', idle 300 min"
  echo "$2: ${STATE:-down}"
  ;;
up)
  : >"$CALLS.up"
  sleep "${UP_SECONDS:-0}"
  # The real `up` ends by saying where the bar came from.
  echo "shadow: up" >&2
  exit "${UP_STATUS:-0}"
  ;;
ipc) exit 1 ;;
esac
STUB
chmod +x "$skill/shadow.sh"

# The copied script reaches the shadow's HOME under the cache, and the data folder without --out.
export CALLS=$work/calls XDG_CACHE_HOME=$work/cache XDG_DATA_HOME=$work/data
pictures() {
  : >"$CALLS"
  rm -f "$CALLS.up"
  "$fake/demo/style-pictures.sh" --out "$work/out" >"$work/log" 2>&1
}
calls() { tr '\n' ' ' <"$CALLS"; }

STATE=up pictures
[[ $(calls) == "status " ]] || fail "a shadow that is already up was touched: $(calls)"
UP_STATUS=1 pictures
[[ $(calls) == "status up " ]] || fail "a failed up was followed by: $(calls)"
REAPS=1 pictures
[[ $(calls) == "status up ipc down " ]] || fail "a reap message stopped the run, or its own shadow stayed up: $(calls)"

# signalled SIGNAL TARGET_PREFIX EXIT_STATUS: the signal lands while `up` runs, on the script or on its process group.
signalled() {
  local signal=$1 group=$2 want=$3 pid status=0
  : >"$CALLS"
  rm -f "$CALLS.up"
  UP_SECONDS=1 "$fake/demo/style-pictures.sh" --out "$work/out" >"$work/log" 2>&1 &
  pid=$!
  for _ in $(seq 100); do
    [[ -e $CALLS.up ]] && break
    sleep 0.05
  done
  kill "-$signal" -- "$group$pid"
  wait "$pid" || status=$?
  ((status == want)) || fail "$signal during up exited $status, not $want"
  [[ $(calls) == "status up down " ]] || fail "$signal during up left: $(calls)"
}
signalled TERM "" 143
signalled INT - 130
signalled HUP - 143

# The signal also kills whatever reads the script's output, so nothing written after it can arrive.
: >"$CALLS"
rm -f "$CALLS.up"
UP_SECONDS=1 "$fake/demo/style-pictures.sh" --out "$work/out" 2>&1 | cat >"$work/log" &
for _ in $(seq 100); do
  [[ -e $CALLS.up ]] && break
  sleep 0.05
done
kill -INT -- "-$(jobs -p %%)"
wait
[[ $(calls) == "status up down " ]] || fail "INT during up with piped output left: $(calls)"

((failures == 0)) || exit 1
echo "ok: style-pictures takes down only the shadow it brought up"
