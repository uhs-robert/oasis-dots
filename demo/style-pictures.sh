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

[[ $(shadow status "$name") == "$name: down" ]] || die "shadow '$name' is already up; take it down or set STYLE_PICTURES_SHADOW"
work=$(mktemp -d)
# Beside the pictures, so the final rename cannot leave half a file.
partial=$out/.partial-$$.webp
cleanup() {
  shadow down "$name" >/dev/null 2>&1 || log "style-pictures: could not take shadow '$name' down"
  rm -rf "$work" "$partial"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

if ((own)); then
  shadow up "$name" --from "$repo" >&2
else
  SHADOW_CLEAN=1 shadow up "$name" --from "$repo" >&2
fi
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
