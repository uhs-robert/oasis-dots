#!/usr/bin/env bash
# Run the staged login greeter through the real-hardware path (a PanelWindow per screen) in a shadow, with no user fonts, and screenshot it.
# --extra-skin and --style stage a skin (the fallback fixture) and pick it; --check-log fails on any skin warning in the log.
# The default `just greeter-preview` window skips that path, which hid the G3b font-order bug (#1028).
set -euo pipefail

repo=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
shadow="$repo/.claude/skills/shadow/shadow.sh"
name=greeter
layer=qs-greeter
usage="usage: greeter-preview.sh [--name SHADOW] [--scale N] [--size WxH] [--out PATH] [--extra-skin FILE] [--style NAME] [--wait SECS] [--check-log]   # prints the log line and the PNG path"
scale=1.6 size=2560x1600 out='' extra_skin='' style='' wait_secs=2 check_log=0

die() {
  echo "greeter-preview: $*" >&2
  exit 1
}

while (($# > 0)); do
  case $1 in
  --scale) scale=${2:?$usage} && shift 2 ;;
  --size) size=${2:?$usage} && shift 2 ;;
  --out) out=${2:?$usage} && shift 2 ;;
  --name) name=${2:?$usage} && shift 2 ;;
  --extra-skin) extra_skin=${2:?$usage} && shift 2 ;;
  --style) style=${2:?$usage} && shift 2 ;;
  --wait) wait_secs=${2:?$usage} && shift 2 ;;
  --check-log) check_log=1 && shift ;;
  *) die "$usage" ;;
  esac
done

work=$(mktemp -d)
qs_pid=
cleanup() {
  [[ -n $qs_pid ]] && kill "$qs_pid" 2>/dev/null || true
  "$shadow" down "$name" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

# Under bash, as the installer runs it: zsh does not glob the font list the way stage_greeter expects.
export DOTFILES_DIR=$repo
# shellcheck source=/dev/null
source "$repo/lib/install/load.sh"
stage_greeter "$work/stage" "$repo" >/dev/null

# The extra skin and the style go into the staged temp tree only, never into the repo or /etc/greetd.
if [[ -n $extra_skin ]]; then
  [[ -f $extra_skin ]] || die "no skin file $extra_skin"
  cp "$extra_skin" "$work/stage/features/lock/skins/$(basename "$extra_skin")"
fi
if [[ -n $style ]]; then
  [[ $style =~ ^[a-z0-9_]+$ ]] || die "bad style name $style"
  # The greeter reads /var/lib/qs-greeter before its own greeter.json, so the staged copy reads a temp data dir instead.
  mkdir -p "$work/data-dir"
  jq -ce --arg style "$style" '.lock_style = $style' /var/lib/qs-greeter/greeter.json 2>/dev/null >"$work/data-dir/greeter.json" ||
    jq -nc --arg style "$style" '{lock_style: $style}' >"$work/data-dir/greeter.json"
  sed -i "s|readonly property string data_dir: \"/var/lib/qs-greeter\"|readonly property string data_dir: \"$work/data-dir\"|" "$work/stage/Greeter.qml"
  grep -q "$work/data-dir" "$work/stage/Greeter.qml" || die "could not point the staged Greeter.qml at $work/data-dir"
fi

"$shadow" down "$name" >/dev/null 2>&1 || true
"$shadow" up "$name" --size "$size" >&2
# The shadow output is created at scale 1, and Hyprland rejects scales that do not divide the size (1.5 at 2560x1600); this changes it before the greeter maps.
"$shadow" hyprctl "$name" eval "hl.monitor({ output = 'WAYLAND-1', mode = '${size}@60', position = '0x0', scale = '$scale' })" >/dev/null

runtime=/tmp/shadow-$UID-$name
signature=$(<"${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name/signature")
wl_socket=$(<"${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name/wl-socket")
log=$work/qs.log
mkdir -p "$work"/{home,state,cache,data}

# env -i with a fake HOME and no FONTCONFIG_FILE: the owner's user fonts are invisible, as on the greeter user, so only the bundled fonts can supply Barlow.
# GREETD_SOCK is absent, so this is a preview; QS_GREETER_SCREENS makes it build the per-screen windows anyway.
env -i HOME="$work/home" USER="$USER" PATH=/usr/bin LANG=C.UTF-8 XDG_RUNTIME_DIR="$runtime" WAYLAND_DISPLAY="$wl_socket" \
  HYPRLAND_INSTANCE_SIGNATURE="$signature" XDG_CACHE_HOME="$work/cache" XDG_STATE_HOME="$work/state" XDG_DATA_HOME="$work/data" \
  QS_DISABLE_CRASH_HANDLER=1 QS_GREETER_STATE="$work/state" QS_GREETER_SCREENS=1 qs -p "$work/stage" >"$log" 2>&1 &
qs_pid=$!

for _ in $(seq 100); do
  "$shadow" hyprctl "$name" layers -j | jq -e --arg ns "$layer" 'any(.[].levels[][]; .namespace == $ns)' >/dev/null && break
  sleep 0.1
done
sleep "$wait_secs"
if [[ -z $out ]]; then out=$(mktemp --suffix=.png "${TMPDIR:-/tmp}/greeter-preview-XXXXXX"); fi
# The trap still tears the shadow down on these exits.
"$shadow" shot "$name" "$layer" --out "$out" >/dev/null || die "no $layer screenshot (the greeter never mapped, or the capture was blank); qs log tail: $(tail -n 15 "$log")"
[[ -s $out ]] || die "screenshot $out is missing or empty"
grep -m1 'greeter: fonts_ready=' "$log" || die "no fonts_ready line; qs log tail: $(tail -n 15 "$log")"
echo "$out"

# Every WARN line from a skin file fails here, the Unable-to-assign ones included: this runs before a merge, not on a lock.
avatar_missing='Cannot open: file://.*(/\.face|/faces/[^/]+|/AccountsService/icons/[^/]+)$'
if ((check_log)); then
  echo "greeter: qs pid $qs_pid"
  plain=$(sed 's/\x1b\[[0-9;]*m//g' "$log")
  grep -E 'SkinWatch|Greeter: skin|@features/lock/skins/' <<<"$plain" || true
  # A missing avatar is the machine's state, not a skin bug: the skins fall back to a drawn one.
  skin_warns=$(grep -E '^\s*WARN\s+\S+:\s+(QML \S+ at )?@features/lock/skins/' <<<"$plain" | grep -vE "$avatar_missing" || true)
  if [[ -n $skin_warns ]]; then
    echo "greeter-preview: skin warnings in the log" >&2
    exit 3
  fi
fi
