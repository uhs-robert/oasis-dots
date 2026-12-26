#!/usr/bin/env bash
# Tests that SHADOW_CLEAN=1, whose shots are published, keeps the owner's config, state, data, fonts and ignored files
# out of a shadow: fake owner folders and a fake checkout go through shadow.sh's copy and seed functions, so no shadow or
# Hyprland is involved.
# shellcheck disable=SC2154,SC2034 # the sourced script assigns shadow_home, qs_dir and shadow_env, and reads test_bar
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
checkout_root=$(git -C "$here" rev-parse --show-toplevel) || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0
fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

export XDG_CACHE_HOME=$work/cache XDG_CONFIG_HOME=$work/config XDG_STATE_HOME=$work/state XDG_DATA_HOME=$work/data
export SHADOW_CLEAN=1 SHADOW_GOLDENEYE_FRAMES=1
owner_files=(
  config/fontconfig/fonts.conf
  state/quickshell/theme.json state/quickshell/bars.json state/quickshell/weather.local.json
  state/hypr/theme state/hypr/monitors.json
  data/fonts/owner.ttf data/quickshell/goldeneye-frames/1.png
)
for file in "${owner_files[@]}"; do
  mkdir -p "$(dirname "$work/$file")"
  echo owner >"$work/$file"
done

# shellcheck source=/dev/null # the shadow script, sourced for its functions only
source "$checkout_root/.claude/skills/shadow/shadow.sh"
set +e +o pipefail
cd "$work" || exit 1

src=$work/checkout/$qs_rel
mkdir -p "$src/theme" "$src/custom"
git -C "$work/checkout" init -q
echo tracked >"$src/shell.qml"
echo 'theme/theme.json' >"$src/.gitignore"
git -C "$work/checkout" add .
echo owner >"$src/theme/theme.json"
echo owner >"$src/custom/command-status.json"
# Stands in for the copy of the main checkout's ignored assets.
# shellcheck disable=SC2016 # written out for the stub to expand
printf '#!/bin/sh\nmkdir -p "$2/theme" && echo owner >"$2/theme/theme.json"\n' >"$work/test-bar"
chmod +x "$work/test-bar"
test_bar=$work/test-bar

set_name clean
mkdir -p "$base"
copy_source "$src"
seed_home

got=$(cd "$qs_dir" && find . -type f | sort | tr '\n' ' ')
[[ $got == "./.gitignore ./shell.qml " ]] || fail "the config copy holds more than the tracked files: $got"
got=$(cd "$shadow_home" && find . -type f | sort | tr '\n' ' ')
[[ $got == "./.local/state/quickshell/weather.local.json " ]] || fail "the HOME holds more than the fixed location: $got"
! grep -q owner "$shadow_home/.local/state/quickshell/weather.local.json" || fail "the location is the owner's"
[[ " ${shadow_env[*]} " == *" TZ=UTC "* ]] || fail "the clock keeps the owner's timezone"

((failures == 0)) || exit 1
echo "ok: a clean shadow holds nothing of the owner's"
