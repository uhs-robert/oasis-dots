#!/usr/bin/env bash
# demo/stills.sh
# Takes the README stills that need no live desktop, in one shadow bar, and builds a contact sheet. Publishes nothing.

set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
# Two runs with different names and groups can work side by side; at most 8 characters.
name=${STILLS_SHADOW:-stills}
shadow_base=${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name
shadow_home=$shadow_base/home
runtime=/tmp/shadow-$UID-$name

STILLS_OUT_DIR=${STILLS_OUT_DIR:-$HOME/Pictures/oasis-stills/$(date +%Y-%m-%d_%Hh%Mm%Ss)}
# One image behind the bars; empty leaves the plain background.
STILLS_WALLPAPER=${STILLS_WALLPAPER:-}
STILLS_QUALITY=${STILLS_QUALITY:-92}
# HyprVim writes the which-key menu here each time a submap opens; the shot replays the last one.
STILLS_WHICHKEY=${STILLS_WHICHKEY:-${XDG_RUNTIME_DIR:-/run/user/$UID}/hyprvim/whichkey.json}
STILLS_HYPRVIM=${STILLS_HYPRVIM:-$HOME/.local/share/dotfiles/repos/hyprvim}
# Folder the sample windows show; the bar prints its path.
STILLS_CWD=${STILLS_CWD:-$HOME/dotfiles}

bar_styles=(oasis modern neovim metroid ps1 reticle)
weather_styles=(oasis modern neovim terminal crt nes gameboy snes ps1 ff7 goldeneye ps2 tie halflife metroid reticle)
volume_styles=(oasis crt ps1)
groups=(bars weather volume settings calendar notifications region lock whichkey keybinds prompt overview)

log() { printf '%s\n' "$*" >&2; }
die() {
  log "stills: $*"
  exit 1
}

# shellcheck source=shadow-lib.sh
source "$repo/demo/shadow-lib.sh"

# The command status module runs scripts the shadow does not have, so it would show a warning in every shot. The
# crops expect a bar at the top, wherever the owner keeps theirs.
pin_top_bar() {
  local bars=$shadow_home/.local/state/quickshell/bars.json
  [[ -f $bars ]] || return 0
  jq '(.. | objects | select(has("place")) | .place.cmdstatus) = "hidden" | .shared.position = "top" | .positions = {}' "$bars" >"$bars.new" && mv "$bars.new" "$bars"
  sleep 1
}

# Saves the box "x0 y0 x1 y1" of a shot as WebP; a quality of "lossless" keeps every pixel.
crop_webp() {
  python3 - "$@" <<'PY'
import sys
from PIL import Image
source, target, quality, box = sys.argv[1:]
options = {"lossless": True, "quality": 100} if quality == "lossless" else {"quality": int(quality)}
image = Image.open(source).convert("RGB")
x0, y0, x1, y1 = map(int, box.split())
image.crop((x0, y0, min(image.width, x1), min(image.height, y1))).save(target, "WEBP", method=6, **options)
PY
}

# Crops a whole-output shot to a layer; `bar` also keeps the strip of bar above it, as the README's popup shots show it.
save_layer() {
  local out=$1 namespace=$2 keep=${3:-} full=$STILLS_OUT_DIR/.full.png rect x y w h margin=0
  shadow shot "$name" --out "$full" >/dev/null
  rect=$(shadow hyprctl "$name" layers -j | jq -r --arg ns "$namespace" '[.[].levels[][] | select(.namespace == $ns)][0] // empty | "\(.x) \(.y) \(.w) \(.h)"')
  [[ -n $rect ]] || die "no $namespace layer for $out"
  read -r x y w h <<<"$rect"
  local top=$y
  if [[ $keep == bar ]]; then
    margin=10
    top=0
  fi
  crop_webp "$full" "$STILLS_OUT_DIR/$out.webp" "$STILLS_QUALITY" "$((x > margin ? x - margin : 0)) $top $((x + w + margin)) $((y + h + margin))"
  rm -f "$full"
  log "stills: $out"
}

popup_still() {
  local style=$1 popup=$2 out=$3
  set_style "$style"
  open_popup "$popup"
  save_layer "$out" quickshell-popup bar
  close_popup
}

### sample data ###

seed_calendar() {
  mkdir -p "$shadow_home/.cache/calendar"
  python3 - "$shadow_home/.cache/calendar/events.json" <<'PY'
import json, sys
from datetime import datetime, timedelta
now = datetime.now().astimezone()
today = now.replace(hour=0, minute=0, second=0, microsecond=0)
# day offset, start hour, minutes, title, location, has a call link
plan = [
    (0, 9.5, 30, "Standup", "", True), (0, now.hour + (now.minute + 13) / 60, 30, "Sync with Saria", "", True), (0, 13, 60, "Design review", "Room 2", True), (0, 16, 45, "Release planning", "", True),
    (1, 10, 60, "Pairing", "", True), (2, 12, 60, "Lunch with Navi", "Lon Lon Ranch", False), (4, 15, 30, "Retro", "", True),
    (6, 9.5, 30, "Standup", "", True), (9, 11, 60, "Demo day", "Room 1", False), (-2, 14, 45, "Roadmap", "", True), (-6, 10, 30, "Interview", "", True),
]
events = []
for number, (day, hour, minutes, title, location, call) in enumerate(plan):
    start = today + timedelta(days=day, hours=hour)
    events.append({
        "uid": f"demo-{number}", "title": title, "start": start.isoformat(), "end": (start + timedelta(minutes=minutes)).isoformat(),
        "all_day": False, "location": location, "join_url": "https://meet.google.com/demo" if call else "", "event_url": "",
        "status": "confirmed", "organizer": "", "attendees": [],
    })
span = {"window_start": (today - timedelta(days=45)).isoformat(), "window_end": (today + timedelta(days=60)).isoformat()}
json.dump({"updated": now.isoformat(), "source": "demo", **span, "events": events}, open(sys.argv[1], "w"))
PY
  ipc calendar refresh
}

notify() { DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/bus" timeout 3 notify-send "$@" >/dev/null; }

seed_notifications() {
  notify -a Firefox "Download complete" "oasis-dots.tar.gz"
  notify -a Calendar "Design review in 5 minutes" "Release planning, Room 2"
  notify -a kitty "just check finished" "All checks passed"
  notify -a Updates "14 updates available" "pacman 9, AUR 5"
  # Toasts would sit over the popup's corner.
  sleep 1
  ipc notifications dismiss_all
  sleep 1
}

spawn_window() { shadow spawn "$name" foot --app-id "$1" -o "font=monospace:size=${3:-11}" sh -c "${2:-sleep infinity}"; }

hypr_eval() { shadow hyprctl "$name" eval "$1" >/dev/null; }

close_windows() {
  hypr_eval 'for _, w in ipairs(hl.get_windows()) do hl.dispatch(hl.dsp.window.close({ window = "address:" .. w.address })) end'
  sleep 0.6
}

### groups ###

still_bars() {
  local style
  spawn_window firefox
  spawn_window kitty "cd '$STILLS_CWD' && nvim -u NONE -R README.md"
  for style in "${bar_styles[@]}"; do
    set_style "$style"
    # Reticle draws itself in over a few seconds.
    [[ $style != reticle ]] || sleep 4
    save_layer "bar-$style" "$(bar_namespace)"
  done
}

bar_namespace() {
  shadow hyprctl "$name" layers -j | jq -r '[.[].levels[][] | select(.y == 0 and .w >= 1900 and .h > 10 and .h < 100)][0].namespace // empty'
}

still_weather() {
  local style
  for style in "${weather_styles[@]}"; do popup_still "$style" weather "weather-$style"; done
}

still_volume() {
  local style
  # The session manager that `audio` starts resets the sink's level.
  shadow audio "$name" start
  sleep 1
  shadow volume "$name" 62
  for style in "${volume_styles[@]}"; do popup_still "$style" volume "volume-$style"; done
  shadow audio "$name" stop
}

still_settings() { popup_still crt settings tour-settings-crt; }
still_calendar() {
  seed_calendar
  popup_still gameboy clock tour-calendar-gameboy
}
still_notifications() {
  seed_notifications
  popup_still ps1 notifications tour-notifications-ps1
}

still_region() {
  local i
  set_style ps1
  spawn_window foot "cd '$STILLS_CWD' && ls -C home docs lib && sleep infinity" 18
  sleep 0.5
  ipc screenshot select false toolbar
  sleep 2
  for ((i = 0; i < 3; i++)); do shadow keys "$name" -M shift l -m shift; done
  for ((i = 0; i < 2; i++)); do shadow keys "$name" -M shift j -m shift; done
  shadow keys "$name" v
  for ((i = 0; i < 5; i++)); do shadow keys "$name" -M shift l -m shift; done
  for ((i = 0; i < 2; i++)); do shadow keys "$name" -M shift j -m shift; done
  shadow keys "$name" i
  sleep 0.8
  save_layer region-ps1 quickshell-region
  ipc screenshot close
  sleep 0.5
}

still_lock() {
  set_style reticle
  sleep 3
  ipc lock preview reticle
  sleep 2.5
  save_layer lock-reticle quickshell-lock-preview
  ipc lock preview_close
}

still_whichkey() {
  local payload=$shadow_base/whichkey.json
  [[ $(jq -r .title "$STILLS_WHICHKEY" 2>/dev/null) == Leader ]] || {
    log "stills: skipped which-key; open the Leader menu once (SUPER+SPACE) and run this group again"
    return 0
  }
  jq '.screen = "WAYLAND-1"' "$STILLS_WHICHKEY" >"$payload"
  set_style ps1
  ipc hyprvim_whichkey open "$payload"
  sleep 1.5
  save_layer whichkey-leader quickshell-whichkey
  ipc hyprvim_whichkey close
  sleep 0.5
}

still_keybinds() {
  local shim=$shadow_base/shim/hyprctl
  # The picker lists `hyprctl binds`, and the shadow has none of its own, so that one call answers with the desktop's.
  hyprctl binds -j >"$shadow_base/binds.json"
  printf '#!/bin/sh\n[ "$*" = "binds -j" ] && exec cat "%s"\nexec /usr/bin/hyprctl "$@"\n' "$shadow_base/binds.json" >"$shim"
  chmod +x "$shim"
  set_style oasis
  ipc picker open keybinds
  sleep 1.5
  shadow keys "$name" -d 60 window
  sleep 1
  save_layer picker-keybinds quickshell-popup
  ipc picker close
  rm -f "$shim"
  sleep 0.5
}

prompt_still() {
  local out=$1 typed=$2 scratch=$shadow_base/prompt
  mkdir -p "$scratch/tmp"
  lua "$repo/demo/prompt-spec.lua" "$STILLS_HYPRVIM" "$scratch" >"$scratch/spec.json"
  ipc hyprvim_prompt open "$scratch/spec.json"
  sleep 1.2
  shadow keys "$name" -d 60 "$typed"
  sleep 1
  save_layer "$out" quickshell-popup
  ipc hyprvim_prompt close
  sleep 0.6
}

still_prompt() {
  set_style oasis
  prompt_still prompt-menu "work"
  prompt_still prompt-args "active_opacity "
}

still_overview() {
  local slot
  set_style ps1
  shadow hyprctl "$name" output create headless SIDE >/dev/null
  # Headless outputs come up scaled, and grim would then scale the whole shot.
  hypr_eval 'hl.monitor({ output = "SIDE", mode = "1920x1080", position = "1920x0", scale = 1 })'
  sleep 1.5
  for slot in 1 2 3; do
    hypr_eval "hl.dispatch(hl.dsp.focus({ monitor = \"WAYLAND-1\" }))"
    hypr_eval "hl.dispatch(hl.dsp.focus({ workspace = $((slot + 10)) }))"
    spawn_window kitty "cd '$STILLS_CWD' && nvim -u NONE -R +'syntax on' README.md"
    ((slot == 2)) || spawn_window firefox "cd '$STILLS_CWD' && ls -C --color=always home && sleep infinity"
  done
  hypr_eval 'hl.dispatch(hl.dsp.focus({ monitor = "SIDE" }))'
  spawn_window kitty "cd '$STILLS_CWD' && git log --oneline --graph --color=always -60 && sleep infinity"
  hypr_eval 'hl.dispatch(hl.dsp.focus({ monitor = "WAYLAND-1" }))'
  sleep 0.5
  ipc overview open
  sleep 2
  save_layer tour-overview-ps1 quickshell-overview bar
  ipc overview close
  sleep 0.6
}

contact_sheet() {
  python3 - "$STILLS_OUT_DIR" <<'PY'
import pathlib, sys
from PIL import Image, ImageDraw
folder = pathlib.Path(sys.argv[1])
column, gap, label = 440, 12, 18
heights = [0] * 4
placed = []
for path in sorted(folder.glob("*.webp")):
    image = Image.open(path).convert("RGB")
    size = image.size
    if image.width > column:
        image = image.resize((column, max(1, image.height * column // image.width)), Image.LANCZOS)
    index = heights.index(min(heights))
    placed.append((path.stem, size, image, index * (column + gap), heights[index]))
    heights[index] += image.height + label + gap
sheet = Image.new("RGB", (4 * (column + gap), max(heights)), "#222222")
draw = ImageDraw.Draw(sheet)
for stem, size, image, x, y in placed:
    draw.text((x, y + 2), f"{stem}  {size[0]}x{size[1]}", fill="white")
    sheet.paste(image, (x, y + label))
sheet.save(folder / "contact-sheet.png")
PY
}

start_shadow() {
  # Published stills show a real forecast, not the canned one shadows default to.
  SHADOW_REAL_WEATHER=1 SHADOW_SINK_LABEL="Speakers" shadow up "$name" --desktop >&2
  export SHADOW_APP_LABEL=Firefox
  trap 'shadow down "$name" >/dev/null 2>&1 || true' EXIT
  pin_top_bar
  if [[ -n $STILLS_WALLPAPER ]]; then
    [[ -f $STILLS_WALLPAPER ]] || die "no wallpaper at $STILLS_WALLPAPER"
    mkdir -p "$shadow_home/.config/hypr"
    printf 'splash = false\nipc = false\nwallpaper {\n  monitor =\n  path = %s\n  fit_mode = cover\n}\n' "$STILLS_WALLPAPER" >"$shadow_home/.config/hypr/hyprpaper.conf"
    # `spawn` waits for a window, which hyprpaper never maps, so a short-lived terminal goes with it.
    shadow spawn "$name" sh -c 'hyprpaper & foot sleep 2; wait'
    sleep 3
  fi
}

main() {
  local wanted=("$@") group known
  ((${#wanted[@]} > 0)) || wanted=("${groups[@]}")
  for group in "${wanted[@]}"; do
    known=" ${groups[*]} "
    [[ $known == *" $group "* ]] || die "unknown group '$group' (one of: ${groups[*]})"
  done
  mkdir -p "$STILLS_OUT_DIR"
  start_shadow
  for group in "${wanted[@]}"; do
    "still_$group"
    close_windows
  done
  contact_sheet
  printf '%s\n' "$STILLS_OUT_DIR"
}

main "$@"
