#!/usr/bin/env bash
# demo/style-pictures.sh
# Shoots each style's picture for the style gallery in Settings: the top right of a shadow bar, with the upper part of
# the Weather menu and the volume OSD moved in beside it. The forecast is always a made-up daytime one.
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
SHADOW_CLEAN=$clean SHADOW_SINK_LABEL=Speakers setsid sh -c '"$@" >"$0.log" 2>&1 && : >"$0"' "$owned" "$shadow_sh" up "$name" --from "$repo" &
up_pid=$!
# A trapped signal ends `wait` early.
while kill -0 "$up_pid" 2>/dev/null; do wait "$up_pid" || true; done
cat "$owned.log" >&2 || true
((! interrupted)) || exit "$interrupted"
trap 'exit 130' INT
trap 'exit 143' TERM HUP
[[ -e $owned ]] || die "shadow '$name' did not come up"
pin_top_bar

bars=$shadow_home/.local/state/quickshell/bars.json
# A shadow with nothing of the owner's has no saved layout yet.
[[ -f $bars ]] || echo '{}' >"$bars"
owner_clock=$(jq -r '.shared.place.clock // "center"' "$bars")

# The crop's left edge falls inside the centre island, so a clock there is hidden. A lualine bar draws it at the right
# end instead, in view.
place_clock() {
  local side=$owner_clock
  if [[ $side == center ]] && ! grep -q 'bar_lualine: true' "$shadow_base/qs/styles/$1/tokens.js"; then
    side=hidden
  fi
  jq --arg side "$side" '.shared.place.clock = $side' "$bars" >"$bars.new" && mv "$bars.new" "$bars"
}

# Makes the bar's weather preview show the fixture's own forecast, at 2 pm at a made-up place, rather than lay it over a
# fetched one. Only the shadow's copy of the fixture changes, and the preview stops the bar fetching.
load_forecast() {
  local fixture=$shadow_base/qs/features/weather/WeatherFixture.js log=$shadow_base/logs/qs.log loaded
  loaded=$(grep -c 'Configuration Loaded' "$log")
  sed -i 's/^function apply(/function apply_fixture(/' "$fixture"
  grep -q '^function apply_fixture(' "$fixture" || die "no apply() in the weather fixture"
  cat >>"$fixture" <<'JS'

function apply(name, target) {
    const afternoon = new Date().setUTCHours(14, 0, 0, 0);
    apply_fixture(name, target, true, afternoon);
    // The fixture's rows are UTC instants; the bar expects the location's wall clock read as this machine's time.
    const wall_clock = row => Object.assign({}, row, { dt: new Date(row.dt.slice(0, -1)).toISOString() });
    target.hours = target.hours.map(wall_clock);
    target.aq_hours = target.aq_hours.map(wall_clock);
    target.location_name = "Kokiri Forest";
    // Holds the location's clock at 2 pm whenever the run is.
    target.utc_offset = Math.ceil((afternoon - Date.now()) / 1000);
    return true;
}
JS
  # Quickshell reloads on a changed QML file, not a changed script.
  echo "// reload $RANDOM" >>"$shadow_base/qs/shell.qml"
  for _ in $(seq 150); do
    (($(grep -c 'Configuration Loaded' "$log") <= loaded)) || break
    sleep 0.1
  done
  # The old instance would answer the preview too, with its fetched forecast underneath.
  (($(grep -c 'Configuration Loaded' "$log") > loaded)) || die "the bar did not reload"
  # The log line comes a moment before the new instance answers IPC.
  for _ in $(seq 50); do
    [[ $(shadow ipc "$name" weather preview base 2>&1) != ok ]] || return 0
    sleep 0.2
  done
  die "the made-up forecast did not load"
}

# Writes the gallery picture: the top right of the screen with the Weather menu open, its cut lower edge faded, and the
# OSD moved from where it shows into the free room left of the menu.
compose() {
  python3 - "$@" <<'PY'
import json
import sys

from PIL import Image, ImageChops

width, height, gap, fade = 1024, 576, 16, 48
work, target = sys.argv[1:]


def shot(name):
    return Image.open(f"{work}/{name}.png").convert("RGB")


def layer(name, namespace):
    with open(f"{work}/{name}.layers.json") as file:
        for monitor in json.load(file).values():
            for level in monitor["levels"].values():
                for item in level:
                    if item["namespace"] == namespace:
                        return (item["x"], item["y"], item["x"] + item["w"], item["y"] + item["h"])
    sys.exit(f"no {namespace} layer")


# Where `after` differs from `before` inside a layer, below the bar.
def drawn(before, after, rect, what):
    bands = ImageChops.difference(before, after).point(lambda v: 255 if v > 3 else 0)
    mask = bands.convert("L").point(lambda v: 255 if v else 0)
    inside = Image.new("L", mask.size, 0)
    inside.paste(255, (rect[0], max(rect[1], bar), rect[2], rect[3]))
    mask = ImageChops.multiply(mask, inside)
    box = mask.getbbox()
    if not box:
        sys.exit(f"the {what} did not show")
    return mask.crop(box), box


closed, weather, volume = shot("closed"), shot("weather"), shot("osd")
bar = layer("weather", "quickshell")[3]
menu_layer = layer("weather", "quickshell-popup")
_, menu = drawn(closed, weather, menu_layer, "Weather menu")
osd_mask, osd = drawn(closed, volume, layer("osd", "quickshell-osd"), "volume OSD")

left = closed.width - width
picture = weather.crop((left, 0, closed.width, height))
# Only a menu that goes on below the crop fades, into what is behind it.
if menu_layer[3] > height:
    cut = (menu[0], height - fade, menu[2], height)
    ramp = Image.linear_gradient("L").resize((menu[2] - menu[0], fade))
    picture.paste(Image.composite(closed.crop(cut), weather.crop(cut), ramp), (cut[0] - left, cut[1]))

osd_width, osd_height = osd[2] - osd[0], osd[3] - osd[1]
room_width, room_height = menu[0] - left - 2 * gap, height - bar - 2 * gap
if osd_width > room_width or osd_height > room_height:
    sys.exit(f"the {osd_width}x{osd_height} volume OSD does not fit beside the Weather menu")
position = (gap + (room_width - osd_width) // 2, bar + gap + (room_height - osd_height) // 2)
picture.paste(volume.crop(osd), position, osd_mask)
picture.save(target, "WEBP", lossless=True, quality=100, method=6)
PY
}

# Layers first: the OSD hides itself after 1.5 s, and a slow shot would leave none to list.
snap() {
  shadow hyprctl "$name" layers -j >"$work/$1.layers.json"
  shadow shot "$name" --out "$work/$1.png" >/dev/null
}

load_forecast

# The OSD only shows on a change and hides itself soon after, so a shot it did not stay fully drawn through is taken
# again.
snap_osd() {
  for _ in 1 2 3; do
    shadow volume "$name" 40
    sleep 0.3
    shadow volume "$name" 55
    shadow wait "$name" osd volume --timeout 10
    sleep 0.2
    snap osd
    [[ $(shadow ipc "$name" osd state) != "open volume" ]] || return 0
  done
  die "$1: the volume OSD kept going away during the shot"
}

# Saves one style's picture, leaving the old one in place unless the new shot is good.
shoot() {
  local style=$1
  place_clock "$style"
  set_style "$style"
  # Reticle draws itself in over a few seconds.
  [[ $style != reticle ]] || sleep 4
  # The OSD first, so the bar already reads its 55 % in the shots after it.
  snap_osd "$style"
  shadow wait "$name" osd closed --timeout 10
  sleep 0.5
  snap closed
  open_popup weather
  # The forecast's bars and art ease in for longer than other menus.
  sleep 1.5
  snap weather
  # A reload would have put a fetched forecast back.
  [[ $(shadow ipc "$name" weather previewing) == base ]] || die "$style: the made-up forecast was gone"
  close_popup

  # The strip the bar sits in against a flat fill of its own corner pixel.
  python3 -c 'import sys; from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
im = im.crop((im.width - 1024, 0, im.width, 40))
im.save(sys.argv[2])
Image.new("RGB", im.size, im.getpixel((0, 0))).save(sys.argv[3])' "$work/closed.png" "$work/strip.png" "$work/flat.png"
  ! is_blank "$work/strip.png" "$work/flat.png" || die "$style: the bar is blank"
  compose "$work" "$partial" || die "$style: no picture"
  mv "$partial" "$out/$style.webp"
  log "style-pictures: $out/$style.webp"
}

for style in "${styles[@]}"; do shoot "$style"; done
printf '%s\n' "$out"
