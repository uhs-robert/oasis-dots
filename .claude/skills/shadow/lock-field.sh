#!/usr/bin/env bash
# Usage: lock-field.sh [--name SHADOW]
# Fails loudly when Hyprland stops listing `solitaryBlockedBy` (with "LOCK" while the session is locked) in
# `hyprctl -j monitors`. scripts/lock-flag compositor-locked relies on that undocumented field to tell a stale 'secure'
# bar from a real lock (#1889). It needs a nested Hyprland, so it is not part of `just check`.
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
trap '"$sh" down "$name"' EXIT

json=$(monitors)
jq -e 'length > 0 and all(.[]; has("solitaryBlockedBy"))' <<<"$json" >/dev/null ||
  fail "hyprctl -j monitors has no solitaryBlockedBy on every monitor; lock-flag compositor-locked would answer 'cannot tell' for good: $json"
jq -e 'any(.[]; .solitaryBlockedBy | index("LOCK"))' <<<"$json" >/dev/null && fail "unlocked shadow already lists LOCK: $json"

"$sh" ipc "$name" lock lock >/dev/null
for _ in $(seq 50); do
  [ "$("$sh" ipc "$name" lock state 2>/dev/null)" = secure ] && break
  sleep 0.2
done
json=$(monitors)
jq -e 'length > 0 and all(.[]; .solitaryBlockedBy | index("LOCK"))' <<<"$json" >/dev/null ||
  fail "locked shadow does not list LOCK on every monitor: $json"

if [ "$fails" -ne 0 ]; then
  echo "lock-field: $fails failed" >&2
  exit 1
fi
echo "lock-field: solitaryBlockedBy and LOCK present as expected"
