#!/usr/bin/env bash
# demo/style-pictures.sh
# Shoots each style's picture for the style gallery in Settings: the top left of a shadow bar with the Start menu open.
#
#   demo/style-pictures.sh [--own] [--out DIR] [style...]
#
# Without --own it writes the pictures the repo ships: default palette and options, nothing of the owner's. With --own
# it uses the saved palette and options and writes to the Quickshell data folder.

set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
qs=$repo/home/quickshell/.config/quickshell
# At most 8 characters; runs side by side need different names.
name=${STYLE_PICTURES_SHADOW:-stylepic}
shadow_base=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name
shadow_home=$shadow_base/home
# x0 y0 x1 y1 of the top left corner of a 1920x1080 output: the bar's left part and the Start menu.
crop="0 0 1024 576"
usage="usage: demo/style-pictures.sh [--own] [--out DIR] [style...]"

log() { printf '%s\n' "$*" >&2; }
die() {
  log "style-pictures: $*"
  exit 1
}

# shellcheck source=shadow-lib.sh
source "$repo/demo/shadow-lib.sh"
# shellcheck source=../.claude/skills/shadow/is-blank.sh
source "$repo/.claude/skills/shadow/is-blank.sh"

own=0
out=""
styles=()
while (($# > 0)); do
  case $1 in
  --own) own=1 ;;
  --out)
    out=${2:?--out needs a directory}
    shift
    ;;
  -h | --help)
    log "$usage"
    exit 0
    ;;
  -*) die "$usage" ;;
  *) styles+=("$1") ;;
  esac
  shift
done

read -ra known < <(sed -n 's/.*readonly property var order: \[\(.*\)\].*/\1/p' "$qs/theme/Style.qml" | tr -d '",')
((${#known[@]} > 0)) || die "no style list in $qs/theme/Style.qml"
((${#styles[@]} > 0)) || styles=("${known[@]}")
for style in "${styles[@]}"; do
  [[ " ${known[*]} " == *" $style "* ]] || die "unknown style '$style' (one of: ${known[*]})"
done

if [[ -z $out ]]; then
  if ((own)); then
    out=${XDG_DATA_HOME:-$HOME/.local/share}/quickshell/style-previews
  else
    out=$qs/assets/style-previews
  fi
fi
mkdir -p "$out"

# `status` also reaps abandoned runs and says so, so only its own line counts.
grep -qxF "$name: down" < <(shadow status "$name") || die "shadow '$name' is already up; take it down or set STYLE_PICTURES_SHADOW"
work=$(mktemp -d)
# Beside the pictures, so the final rename cannot leave half a file.
partial=$out/.partial-$$.webp
# Written only when this run's `up` succeeds: a shadow that another run holds the name of is not ours to take down, and
# a failed `up` has already stopped what it launched and keeps its logs, which `down` would delete.
owned=$work/owned
cleanup() {
  if [[ -e $owned ]]; then
    shadow down "$name" >/dev/null 2>&1 || log "style-pictures: could not take shadow '$name' down"
  fi
  rm -rf "$work" "$partial"
}
trap cleanup EXIT

clean=1
((! own)) || clean=""
# A signal waits for `up` to finish, so there is never a half-started shadow that nobody owns. `up` gets its own
# session so that a signal to the whole process group does not reach it, and writes to a file: the same signal can kill
# the reader of a piped output, and `up` would then fail on its own last message.
interrupted=0
trap 'interrupted=130' INT
trap 'interrupted=143' TERM HUP
# shellcheck disable=SC2016 # expanded by the child shell
SHADOW_CLEAN=$clean setsid sh -c '"$@" >"$0.log" 2>&1 && : >"$0"' "$owned" "$shadow_sh" up "$name" --from "$repo" &
up_pid=$!
# A trapped signal ends `wait` early.
while kill -0 "$up_pid" 2>/dev/null; do wait "$up_pid" || true; done
cat "$owned.log" >&2 || true
((! interrupted)) || exit "$interrupted"
trap 'exit 130' INT
trap 'exit 143' TERM HUP
[[ -e $owned ]] || die "shadow '$name' did not come up"
pin_top_bar

# Saves one style's picture, leaving the old one in place unless the new shot is good.
shoot() {
  local style=$1
  set_style "$style"
  # Reticle draws itself in over a few seconds.
  [[ $style != reticle ]] || sleep 4
  shadow shot "$name" --out "$work/closed.png" >/dev/null
  open_popup start
  shadow shot "$name" --out "$work/open.png" >/dev/null
  close_popup
  crop_webp "$work/closed.png" "$work/closed.webp" lossless "$crop"
  crop_webp "$work/open.png" "$partial" lossless "$crop"
  # The strip the bar sits in against a flat fill of its own corner pixel, then the crop with and without the menu.
  python3 -c 'import sys; from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
im = im.crop((0, 0, im.width, 40))
im.save(sys.argv[2])
Image.new("RGB", im.size, im.getpixel((0, 0))).save(sys.argv[3])' "$work/closed.webp" "$work/strip.png" "$work/flat.png"
  ! is_blank "$work/strip.png" "$work/flat.png" || die "$style: the bar is blank"
  local rc=0
  is_blank "$work/closed.webp" "$partial" || rc=$?
  ((rc == 1)) || die "$style: the Start menu did not show"
  mv "$partial" "$out/$style.webp"
  log "style-pictures: $out/$style.webp"
}

for style in "${styles[@]}"; do shoot "$style"; done
printf '%s\n' "$out"
