#!/usr/bin/env bash
# Usage: lock-field.sh [--name SHADOW]
# Fails loudly when Hyprland stops listing `solitaryBlockedBy` (with "LOCK" while the session is locked, also once the
# bar holding the lock died) in `hyprctl -j monitors`. scripts/lock-flag relies on that undocumented field as the only
# record of the lock (#1889). It needs a nested Hyprland, so it is not part of `just check`.
set -u
name=lkfield
[ "${1:-}" = --name ] && name=${2:?--name needs a value}
sh=$(dirname "$(readlink -f "$0")")/shadow.sh
fails=0
fail() {
  echo "lock-field: FAIL $*" >&2
  fails=$((fails + 1))
}
monitors() { "$sh" hyprctl "$name" -j monitors; }

"$sh" up "$name" --no-audio || exit 1
# Keeps the status of a failed check, and turns a failed teardown into a nonzero exit.
teardown() {
  local status=$?
  "$sh" down "$name" || {
    echo "lock-field: teardown of $name failed" >&2
    ((status)) || status=1
  }
  exit "$status"
}
trap teardown EXIT
# The same shape lock-flag accepts: every monitor lists solitaryBlockedBy as an array of strings.
shape='length > 0 and all(.[]; (.solitaryBlockedBy | type) == "array" and all(.solitaryBlockedBy[]; type == "string"))'

json=$(monitors)
jq -e "$shape" <<<"$json" >/dev/null ||
  fail "hyprctl -j monitors has no array of strings in solitaryBlockedBy on every monitor; lock-flag compositor-locked would answer 'cannot tell' for good: $json"
jq -e "$shape and any(.[]; .solitaryBlockedBy | index(\"LOCK\"))" <<<"$json" >/dev/null && fail "unlocked shadow already lists LOCK: $json"

"$sh" ipc "$name" lock lock >/dev/null
for _ in $(seq 50); do
  [ "$("$sh" ipc "$name" lock state 2>/dev/null)" = secure ] && break
  sleep 0.2
done
json=$(monitors)
jq -e "$shape and all(.[]; .solitaryBlockedBy | index(\"LOCK\"))" <<<"$json" >/dev/null ||
  fail "locked shadow does not list LOCK on every monitor: $json"

# A dead lock (Hyprland's lock-dead screen) must still list LOCK, or a restarted bar would not lock again.
runtime=/tmp/shadow-$UID-$name
killed=()
for pid in $(pgrep -x qs-shadow); do
  grep -qzE "^XDG_RUNTIME_DIR=$runtime\$" "/proc/$pid/environ" 2>/dev/null && kill -KILL "$pid" && killed+=("$pid")
done
for _ in $(seq 50); do
  alive=0
  for pid in "${killed[@]}"; do kill -0 "$pid" 2>/dev/null && alive=1; done
  ((alive)) || break
  sleep 0.1
done
if ((${#killed[@]} == 0 || alive)); then
  fail "no shadow bar was killed and gone (killed: ${killed[*]:-none}), so the dead lock went unchecked"
else
  json=$(monitors)
  jq -e "$shape and all(.[]; .solitaryBlockedBy | index(\"LOCK\"))" <<<"$json" >/dev/null ||
    fail "a dead lock (the bar killed while locked) does not list LOCK on every monitor: $json"
fi

if [ "$fails" -ne 0 ]; then
  echo "lock-field: $fails failed" >&2
  exit 1
fi
echo "lock-field: solitaryBlockedBy and LOCK present as expected"
