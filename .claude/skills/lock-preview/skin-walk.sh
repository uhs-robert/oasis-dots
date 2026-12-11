#!/usr/bin/env bash
# Manual pre-merge check, not in lib/check.sh (see the lock README): walks every lock skin through the preview's phases and keys in a shadow, then loads it on a staged
# login screen, and fails on any skin warning in the log. The lock swaps a skin that errors at run time for the generic
# screen; this catches the error before a merge, the Unable-to-assign warnings included.
#
# Usage: skin-walk.sh [--name SHADOW] [--with-fixture] [skin...]   (default: every features/lock/skins/*.qml)
# Without --name each run picks unused shadow names, so two walks side by side never stop each other's shadows.
# --with-fixture adds the broken fixture skin to the shadow's copy and the walk, which must then fail.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$here" rev-parse --show-toplevel)
shadow="$repo/.claude/skills/shadow/shadow.sh"
skins_dir=$repo/home/quickshell/.config/quickshell/features/lock/skins
name='' with_fixture=0
skins=()
usage="usage: skin-walk.sh [--name SHADOW] [--with-fixture] [skin...]"

while (($# > 0)); do
  case $1 in
  --name) name=${2:?$usage} && shift 2 ;;
  --with-fixture) with_fixture=1 && shift ;;
  -*) echo "$usage" >&2 && exit 2 ;;
  *) skins+=("$1") && shift ;;
  esac
done
if ((${#skins[@]} == 0)); then
  for f in "$skins_dir"/*.qml; do
    f=${f##*/}
    f=${f%.qml}
    skins+=("${f,,}")
  done
fi
((with_fixture)) && skins+=(broken)

shadow_root=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow
named=1
if [[ -z $name ]]; then
  named=0
  # "sw" and 5 digits, plus the greeter's "g", stays within shadow.sh's 8 characters.
  for _ in $(seq 50); do
    name=sw$(printf '%05d' $((RANDOM % 100000)))
    [[ -e $shadow_root/$name || -e $shadow_root/${name}g || -e /tmp/shadow-$UID-$name || -e /tmp/shadow-$UID-${name}g ]] || break
  done
fi
base=$shadow_root/$name
qs_dir=$base/qs
log=$base/logs/qs.log
layer=quickshell-lock-preview
greeter_name=${name:0:7}g
# An 8-character name ending in g would give the greeter the lock's own shadow.
[[ $greeter_name == "$name" ]] && greeter_name=${name:0:7}h
failed=()

# A missing avatar is the machine's state, not a skin bug (the shadow's throwaway HOME has no ~/.face). The baseline
# file lists known skin bugs; a line goes when its bug is fixed.
known='Cannot open: file://.*(/\.face|/faces/[^/]+|/AccountsService/icons/[^/]+)$'
# sed, not grep: an empty baseline is fine, and only a read error stops the walk.
baseline=$(sed -e '/^#/d' -e '/^$/d' "$here/skin-walk.baseline" | paste -sd '|')
[[ -n $baseline ]] && known="$known|$baseline"

greeter_out=$(mktemp)
cleanup() {
  "$shadow" down "$name" >/dev/null 2>&1 || true
  rm -f "$greeter_out"
}
trap cleanup EXIT

# Prints the WARN lines from skin files in its input, less the known ones.
new_warnings() {
  sed 's/\x1b\[[0-9;]*m//g' | grep -E '^\s*WARN\s+\S+:\s+(QML \S+ at )?@features/lock/skins/' | grep -Ev "$known" || true
}

# The new skin warnings logged after line $1.
skin_warnings() { tail -n +"$(($1 + 1))" "$log" | new_warnings; }

wait_for_layer() {
  for _ in $(seq 100); do
    "$shadow" hyprctl "$name" layers -j | jq -e --arg ns "$layer" 'any(.[].levels[][]; .namespace == $ns)' >/dev/null && return 0
    sleep 0.1
  done
  return 1
}

install_fixture() {
  local target=$qs_dir/features/lock/skins/Broken.qml index=$qs_dir/features/lock/skins/index.json
  [[ $(realpath -m "$target") == "$qs_dir/"* && $(realpath -m "$index") == "$qs_dir/"* ]] || exit 3
  cp "$here/fixtures/Broken.qml" "$target"
  jq '. + {broken: {label: "Broken", lock_only: true}}' "$index" >"$index.new" && mv "$index.new" "$index"
  local before
  before=$(grep -c "Configuration Loaded" "$log" || true)
  echo "// skin-walk reload" >>"$qs_dir/shell.qml"
  for _ in $(seq 150); do
    (($(grep -c "Configuration Loaded" "$log" || true) > before)) && break
    sleep 0.1
  done
  sleep 1
}

# One step: keys (or nothing), 1.5 s, then the new skin warnings since now, or since line $since when it is set.
step() {
  local mark warnings
  mark=${since:-$(wc -l <"$log")}
  if (($# > 0)); then "$shadow" keys "$name" "$@" || {
    echo "    keys $* failed" >&2
    return 1
  }; fi
  sleep 1.5
  warnings=$(skin_warnings "$mark")
  [[ -z $warnings ]] && return 0
  printf '%s\n' "$warnings" | sed 's/^/    /' >&2
  return 1
}

walk_preview() {
  local skin=$1 bad=0 phase
  local reply start
  # Marked before the preview opens, so the first step also sees what the skin logs while it loads.
  start=$(wc -l <"$log")
  # Right after a reload the bar answers "Not ready to accept queries yet" for a moment.
  for _ in $(seq 50); do
    reply=$("$shadow" ipc "$name" lock preview "$skin" 2>&1) || true
    [[ $reply == "Not ready"* ]] || break
    sleep 0.1
  done
  [[ $reply == ok ]] || {
    echo "    preview $skin: ${reply:-no reply}" >&2
    return 1
  }
  wait_for_layer || {
    echo "    no preview layer for $skin" >&2
    return 1
  }
  since=$start step || bad=1
  for phase in 1 2 3 4 5; do step "$phase" || bad=1; done
  # Back to idle, then the password keys: i, a letter, Return (fails) and Shift+Return (unlocks). The preview fakes all of it.
  step 1 || bad=1
  step i || bad=1
  step x || bad=1
  step -k Return || bad=1
  step -M shift -k Return -m shift || bad=1
  "$shadow" ipc "$name" lock preview_close >/dev/null
  return "$bad"
}

walk_greeter() {
  local skin=$1 extra=()
  [[ $skin == broken ]] && extra=(--extra-skin "$here/fixtures/Broken.qml")
  local code=0 warnings
  "$here/greeter-preview.sh" --name "$greeter_name" --style "$skin" --check-log "${extra[@]}" >"$greeter_out" 2>&1 || code=$?
  # Exit 3 is greeter-preview's own skin check, which knows no baseline: the lines it printed decide here.
  if ((code != 0 && code != 3)); then
    tail -n 5 "$greeter_out" | sed 's/^/    /' >&2
    return 1
  fi
  warnings=$(new_warnings <"$greeter_out")
  [[ -z $warnings ]] && return 0
  printf '%s\n' "$warnings" | sed 's/^/    /' >&2
  return 1
}

# A name given on the command line may still be up from an earlier run; a picked one is new.
if ((named)); then "$shadow" down "$name" >/dev/null 2>&1 || true; fi
"$shadow" up "$name" >&2
((with_fixture)) && install_fixture

for skin in "${skins[@]}"; do
  lock=ok login=ok
  walk_preview "$skin" || lock=FAIL
  walk_greeter "$skin" || login=FAIL
  echo "$skin: lock $lock, login $login"
  [[ $lock == ok && $login == ok ]] || failed+=("$skin")
done

if ((${#failed[@]})); then
  echo "skin-walk: skin warnings in ${failed[*]}"
  exit 1
fi
echo "skin-walk: all ${#skins[@]} skins clean"
