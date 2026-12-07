#!/usr/bin/env bash
# One bounded pass on a shadow bar: per style, shoot the popup, OSD, which-key, click hints and region selector, then the submap hint bar in frame and floating modes, then build a contact sheet.
set -euo pipefail

shadow="$(dirname "$0")/shadow.sh"
name=smoke
fail_pattern='ERROR|TypeError|ReferenceError|Binding loop|is not a type|Could not set initial property|File not found|is not installed|Cannot assign'
out=""
dry_run=0
self_test=0
styles=()
missing=()

die() {
  echo "smoke: $*" >&2
  exit 1
}

while (($# > 0)); do
  case $1 in
  --out)
    out=${2:?--out needs a directory}
    shift 2
    ;;
  --dry-run)
    dry_run=1
    shift
    ;;
  --self-test)
    self_test=1
    shift
    ;;
  --name)
    name=${2:?--name needs a shadow name}
    shift 2
    ;;
  -*) die "usage: smoke.sh [--out DIR] [--name SHADOW] [--dry-run] [--self-test] [style...]" ;;
  *)
    styles+=("$1")
    shift
    ;;
  esac
done
((${#styles[@]} > 0)) || styles=(ps1 goldeneye metroid neovim)
# Exit 0 when the capture is blank (under 1% of pixels differ from what lies behind it), 1 when not, 2 when it cannot compare.
# The optional third argument "x y w h" crops the second image, which is then a whole-output shot.
is_blank() {
  python3 - "$@" <<'PY'
import sys
try:
    from PIL import Image, ImageChops
    a, b = (Image.open(f).convert("RGB") for f in sys.argv[1:3])
    if len(sys.argv) > 3:
        x, y, w, h = map(int, sys.argv[3].split())
        b = b.crop((x, y, x + w, y + h))
    if a.size != b.size:
        sys.exit(2)
    diff = ImageChops.difference(a, b).convert("L").point(lambda v: 255 if v > 16 else 0)
    changed = diff.histogram()[255]
except Exception:
    sys.exit(2)
sys.exit(0 if changed < 0.01 * a.size[0] * a.size[1] else 1)
PY
}

# Loose on purpose: any labwc started for this shadow counts, even if the launch line drifted from the one `is_host_labwc` matches.
# The slash after the name keeps "sn1" apart from "sn10".
# shellcheck disable=SC2329 # used by restore and the self-test
any_labwc_of() { pgrep -f "^labwc .*/dotfiles/shadow/$1/labwc( |\$)" >/dev/null; }

if ((self_test)); then
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  python3 - "$tmp" <<'PY'
import sys
from PIL import Image, ImageDraw
d = sys.argv[1]
base = Image.new("RGB", (200, 100), (30, 30, 40))
base.save(d + "/a.png")
base.save(d + "/same.png")
other = base.copy()
ImageDraw.Draw(other).rectangle((20, 20, 120, 80), fill=(220, 220, 220))
other.save(d + "/other.png")
PY
  status=0
  if is_blank "$tmp/a.png" "$tmp/same.png"; then echo "ok: identical images read as blank"; else
    echo "FAIL: identical images not blank"
    status=1
  fi
  rc=0
  is_blank "$tmp/a.png" "$tmp/other.png" || rc=$?
  if ((rc == 1)); then echo "ok: different images read as ok"; else
    echo "FAIL: different images not read as ok"
    status=1
  fi
  rc=0
  is_blank "$tmp/a.png" "$tmp/missing.png" || rc=$?
  if ((rc == 2)); then echo "ok: unreadable image reads as a check error"; else
    echo "FAIL: unreadable image not a check error"
    status=1
  fi
  # Lifecycle: down must stop a shadow's labwc (non-dumpable, so found by command line) and only that shadow's.
  # "lcz1" and "lcz10" share a prefix, which a loose match would confuse.
  shadow_root="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow"
  start_labwc_only() {
    local n=$1 runtime="/tmp/shadow-$UID-$1"
    mkdir -p "$shadow_root/$n/labwc" "$runtime"
    chmod 700 "$runtime"
    echo '<labwc_config/>' >"$shadow_root/$n/labwc/rc.xml"
    setsid env -i HOME="$shadow_root/$n" PATH="$PATH" XDG_RUNTIME_DIR="$runtime" WLR_BACKENDS=headless \
      WLR_RENDERER=pixman WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 LABWC_UPDATE_ACTIVATION_ENV=0 \
      labwc -C "$shadow_root/$n/labwc" >/dev/null 2>&1 </dev/null &
    echo "$!" >"$shadow_root/$n/host.sid"
    for _ in $(seq 100); do
      pgrep -fx "labwc -C $shadow_root/$n/labwc" >/dev/null && return 0
      sleep 0.1
    done
    return 1
  }
  # shellcheck disable=SC2329 # called through check
  labwc_alive() { pgrep -fx "labwc -C $shadow_root/$1/labwc" >/dev/null; }
  # shellcheck disable=SC2329
  # shellcheck disable=SC2329
  labwc_gone_loose() { ! any_labwc_of "$1"; }
  # shellcheck disable=SC2329
  labwc_gone() { ! labwc_alive "$1"; }
  check() {
    if "$@"; then echo "ok: $desc"; else
      echo "FAIL: $desc"
      status=1
    fi
  }
  if command -v labwc >/dev/null; then
    # shellcheck disable=SC2015 # the failure branch is the point
    start_labwc_only lcz1 && start_labwc_only lcz10 || {
      echo "FAIL: could not start the lifecycle labwc"
      status=1
    }
    desc="status reads a shadow up while only its labwc lives"
    check test "$("$shadow" status lcz1 | head -1 | cut -d, -f1)" == "lcz1: up"
    "$shadow" down lcz1 >/dev/null 2>&1 || {
      echo "FAIL: down lcz1 failed"
      status=1
    }
    desc="down stops the shadow's labwc"
    check labwc_gone lcz1
    desc="down leaves a shadow whose name extends this one running"
    check labwc_alive lcz10
    desc="the loose match sees the shadow's own labwc"
    check any_labwc_of lcz10
    desc="the loose match does not take lcz10's labwc for lcz1's"
    check labwc_gone_loose lcz1
    desc="status prints down after down"
    check test "$("$shadow" status lcz1)" == "lcz1: down"
    for pid in $(pgrep -fx "labwc -C $shadow_root/lcz10/labwc" || true); do kill -TERM "$pid" 2>/dev/null || true; done
    sleep 0.5
    desc="down succeeds when labwc already exited"
    # shellcheck disable=SC2329
    down_quiet() { "$shadow" down "$1" >/dev/null 2>&1; }
    check down_quiet lcz10
    # Leftovers from a failed run, found by the same exact command line.
    for n in lcz1 lcz10; do
      for pid in $(pgrep -fx "labwc -C $shadow_root/$n/labwc" || true); do kill -KILL "$pid" 2>/dev/null || true; done
      rm -rf "${shadow_root:?}/$n" "/tmp/shadow-$UID-$n"
    done
  else
    echo "skip: labwc is not installed, lifecycle checks not run"
  fi
  exit "$status"
fi
out=${out:-${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/smoke/$(date +%Y%m%d-%H%M%S)}

region_styles=()
for s in "${styles[@]}"; do [[ $s == goldeneye ]] && region_styles+=("$s"); done
for s in "${styles[@]}"; do
  [[ $s != goldeneye ]] && {
    region_styles+=("$s")
    break
  }
done
is_region_style() { [[ " ${region_styles[*]} " == *" $1 "* ]]; }

if ((dry_run)); then
  echo "smoke: out $out"
  for s in "${styles[@]}"; do
    echo "smoke: $s: style set, popup battery, media popup (fake player), osd (voxtype recording), volume and brightness osd, volume popup, which-key (fixture payload), click hints (fixture boxes)$(is_region_style "$s" && echo ', region (pixel, select)')"
  done
  echo "smoke: hint bars (submap, Edit Bar, Edit Bar monitor select): goldeneye with the frame on (top bar, bottom bar), ps1 without it"
  "$shadow" status "$name" | head -1
  exit 0
fi

started_shadow=0
if [[ $("$shadow" status "$name") == "$name: down" ]]; then
  "$shadow" up "$name" >&2
  started_shadow=1
fi

q() { "$shadow" ipc "$name" "$@"; }
sh_hyprctl() { "$shadow" hyprctl "$name" "$@"; }
qlog() { sed 's/\x1b\[[0-9;]*m//g' "${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name/logs/qs.log"; }

# Quickshell reloads its config when a file in it changes, which also rereads the state files; the bar reads the frame
# option and the bar position at load, so a patched state file takes effect by changing a source file. A bare `touch`
# does not reload (the content must change), so a comment line is appended to the shadow's own copy.
reload_bar() {
  local loaded
  loaded=$(qlog | grep -c 'Configuration Loaded')
  echo "// reload $RANDOM$RANDOM" >>"$qs_copy/shell.qml"
  # The old instance still answers IPC while the new one loads, so wait for the log line before asking it anything.
  local seen=0
  for _ in $(seq 150); do
    (($(qlog | grep -c 'Configuration Loaded') > loaded)) && {
      seen=1
      break
    }
    # A config that fails to load leaves the old instance answering, so give up at once.
    grep -q 'Failed to load configuration' < <(qlog | tail -n 5) && return 1
    sleep 0.2
  done
  ((seen)) || return 1
  for _ in $(seq 50); do
    # The windows and the Hyprland event connection settle a moment after the log line.
    q style get >/dev/null 2>&1 && {
      sleep 2
      return 0
    }
    sleep 0.2
  done
  return 1
}

# Keeps the state files the hint pass patches, and notes which did not exist.
save_state() {
  local f
  mkdir -p "$state_backup"
  for f in "${state_files[@]}"; do
    if [[ -e $state_dir/$f ]]; then cp "$state_dir/$f" "$state_backup/$f"; else rm -f "$state_backup/$f"; fi
  done
  state_saved=1
}

# Puts each file back, or removes it when it did not exist before.
restore_state() {
  local f
  for f in "${state_files[@]}"; do
    if [[ -e $state_backup/$f ]]; then cp "$state_backup/$f" "$state_dir/$f"; else rm -f "$state_dir/$f"; fi
  done
}

# patch_state FILE JQ_FILTER [jq args]: the saved copy (an empty object when the file did not exist) through the filter,
# written whole and renamed because the bar watches some of these files.
patch_state() {
  local f=$1 filter=$2
  shift 2
  local src=$state_backup/$f
  [[ -e $src ]] || src=/dev/stdin
  if [[ $src == /dev/stdin ]]; then echo '{}' | jq "$@" "$filter" >"$state_dir/$f.tmp"; else jq "$@" "$filter" "$src" >"$state_dir/$f.tmp"; fi && mv "$state_dir/$f.tmp" "$state_dir/$f"
}

orig_style=$(q style get)
state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name/home/.local/state/quickshell"
qs_copy="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name/qs"
state_backup="$out/state.orig"
state_files=(bars.json theme_options.json typing.json)
state_saved=0
# shellcheck disable=SC2329
restore() {
  "$shadow" player "$name" stop >/dev/null 2>&1 || true
  "$shadow" audio "$name" stop >/dev/null 2>&1 || true
  q popup close >/dev/null 2>&1 || true
  q screenshot close >/dev/null 2>&1 || true
  sh_hyprctl dispatch "hl.dsp.submap('reset')" >/dev/null 2>&1 || true
  if ((state_saved)); then
    restore_state
    ((started_shadow)) || reload_bar || echo "warning: bar did not reload while restoring" >&2
  fi
  if ((started_shadow)); then
    "$shadow" down "$name" >&2 || true
    # The self-test copies the labwc launch line, so only the real up and down can show drift between them.
    if any_labwc_of "$name"; then
      echo "smoke: labwc of '$name' still runs after down" >&2
      exit 1
    fi
    return
  fi
  # A style set can be dropped while the previous one is still applying, so retry until it reads back.
  local _
  for _ in {1..10}; do
    q style set "$orig_style" >/dev/null 2>&1 || true
    sleep 0.4
    [[ $(q style get 2>/dev/null) == "$orig_style" ]] && return
  done
  echo "smoke: could not restore style '$orig_style'; run: shadow.sh ipc $name style set $orig_style" >&2
}
trap restore EXIT

mkdir -p "$out"
log_start=$(qlog | wc -l)

# "x y w h" of a layer grown by pad, clamped at the output's top-left corner like shadow.sh shot.
layer_rect() {
  sh_hyprctl layers -j | jq -r --arg ns "$1" --argjson pad "${2:-0}" '
    [.[].levels[][] | select(.namespace == $ns)] | first // empty
    | (if .x - $pad < 0 then 0 else .x - $pad end) as $x0
    | (if .y - $pad < 0 then 0 else .y - $pad end) as $y0
    | "\($x0) \($y0) \(.w + .x - $x0 + $pad) \(.h + .y - $y0 + $pad)"'
}

layer_geom() { layer_rect "$1"; }

wait_layer() {
  for _ in $(seq 30); do
    [[ -n $(layer_geom "$1") ]] && return 0
    sleep 0.1
  done
  return 1
}

wait_gone() {
  for _ in $(seq 100); do
    [[ -z $(layer_geom "$1") ]] && return 0
    sleep 0.1
  done
  return 1
}

last_rect=""

# Shoots the whole output once the surface is gone and compares the surface's rect with it; records a blank capture as a miss.
check_blank() {
  local style=$1 surface=$2 ns=$3
  local rect=$last_rect
  last_rect=""
  [[ -n $rect ]] || return 0
  wait_gone "$ns" || {
    missing+=("MISS $style $surface-close")
    return 0
  }
  sleep 0.3
  mkdir -p "$out/behind"
  "$shadow" shot "$name" --out "$out/behind/${style}_$surface.png" >/dev/null
  local rc=0
  is_blank "$out/${style}_$surface.png" "$out/behind/${style}_$surface.png" "$rect" || rc=$?
  case $rc in
  0) missing+=("MISS $style $surface-blank") ;;
  1) ;;
  *) missing+=("MISS $style $surface-check") ;;
  esac
}

shoot() {
  local style=$1 surface=$2 ns=$3
  last_rect=$(layer_rect "$ns" 4)
  sh_hyprctl layers -j >"$out/${style}_$surface.layers.json"
  "$shadow" shot "$name" "$ns" --pad 4 --out "$out/${style}_$surface.png" >/dev/null || missing+=("MISS $style $surface")
  [[ -n $(layer_geom "$ns") ]] || missing+=("MISS $style $surface-gone")
}

region_shot() {
  local style=$1 surface=$2 cx cy
  wait_layer quickshell-region || {
    missing+=("MISS $style $surface")
    return 0
  }
  sleep 1
  read -r cx cy < <(sh_hyprctl cursorpos | tr -d ',')
  last_rect="$((cx < 300 ? 0 : cx - 300)) $((cy < 270 ? 0 : cy - 270)) 600 540"
  "$shadow" shot "$name" --out "$out/${style}_$surface.png" >/dev/null
  python3 - "$out/${style}_$surface.png" "$last_rect" <<'PY'
import sys
from PIL import Image
x, y, w, h = map(int, sys.argv[2].split())
Image.open(sys.argv[1]).crop((x, y, x + w, y + h)).save(sys.argv[1])
PY
  "$shadow" keys "$name" -k Escape
  check_blank "$style" "$surface" quickshell-region
}

# The shadow loads no HyprVim, so the HUD is fed a payload of the shape HyprVim writes (keys, groups, a destructive row, footer).
whichkey_payload="$out/whichkey.json"
cat >"$whichkey_payload" <<'JSON'
{
  "title": "Leader",
  "position": "bottom-right",
  "columns": 2,
  "items": [
    { "key": "a", "desc": "Apps", "group": true },
    { "key": "b", "desc": "Browser" },
    { "key": "t", "desc": "Terminal" },
    { "key": "w", "desc": "Windows", "group": true },
    { "key": "f", "desc": "Fullscreen" },
    { "key": "q", "desc": "Close window", "destructive": true }
  ],
  "footer": [{ "key": "ESC", "desc": "close" }, { "key": "BS", "desc": "back" }]
}
JSON

# Numbered boxes as `voxcmd ask hints` sends them; the answer goes to /dev/null since nothing waits on it.
hints_spec="$out/clickhints.json"
cat >"$hints_spec" <<'JSON'
{
  "label": "Which one?",
  "result_path": "/dev/null",
  "choices": [
    { "label": "1", "x": 320, "y": 260, "w": 90, "h": 20 },
    { "label": "2", "x": 760, "y": 420, "w": 140, "h": 22 },
    { "label": "3", "x": 1100, "y": 700, "w": 70, "h": 18 }
  ]
}
JSON

# The shadow must fetch weather for its pinned fake place, never show a seeded copy of the owner's.
weather_cache="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/shadow/$name/home/.cache/quickshell/weather.json"
q popup open weather >/dev/null
for _ in $(seq 100); do
  [[ -s $weather_cache ]] && break
  sleep 0.2
done
if [[ $(jq -r .location_name "$weather_cache" 2>/dev/null) == "Kokiri Forest" ]]; then
  jq '{location_name, lat, lon}' "$weather_cache" >"$out/weather_cache_location.json"
  "$shadow" wait "$name" popup weather --timeout 10 >/dev/null || missing+=("MISS weather popup")
  "$shadow" shot "$name" --out "$out/weather_popup.png" >/dev/null || missing+=("MISS weather popup shot")
else
  missing+=("MISS weather cache does not hold the fake location (offline, or a seeded copy)")
fi
q popup close >/dev/null
sleep 0.5

# The media popup needs a player on the shadow's private bus.
"$shadow" player "$name" start --title "Smoke Test Track" --artist "Smoke Artist" >/dev/null || missing+=("MISS fake player")
# The volume popup's app row and live meters, and the media popup's cava feed, need a playing stream.
"$shadow" audio "$name" start >/dev/null || missing+=("MISS fake audio")

# cava captures the sink when an active link runs from the sink to a node named cava in the shadow's own daemon, so this
# proves a real capture, not just a cava process.
cava_connected() {
  env -u PIPEWIRE_REMOTE PIPEWIRE_RUNTIME_DIR="/tmp/shadow-$UID-$name" pw-dump 2>/dev/null | jq -e '
    ([.[] | select(.type == "PipeWire:Interface:Node" and .info.props["node.name"] == "shadow_sink") | .id] | first) as $sink
    | ([.[] | select(.type == "PipeWire:Interface:Node" and .info.props["node.name"] == "cava") | .id] | first) as $cava
    | [.[] | select(.type == "PipeWire:Interface:Link" and .info.state == "active" and .info["output-node-id"] == $sink and .info["input-node-id"] == $cava)] | length > 0' >/dev/null
}

shot_styles=()
for style in "${styles[@]}"; do
  echo "smoke: $style"
  q style set "$style" >/dev/null
  sleep 1.3
  if [[ $(q style get) != "$style" ]]; then
    missing+=("MISS $style style (unknown name, or it did not apply)")
    continue
  fi

  q popup open battery >/dev/null
  wait_layer quickshell-popup && "$shadow" wait "$name" popup battery >/dev/null && {
    shoot "$style" popup quickshell-popup
  } || missing+=("MISS $style popup")
  q popup close >/dev/null
  check_blank "$style" popup quickshell-popup
  sleep 0.3

  q popup open media >/dev/null
  wait_layer quickshell-popup && "$shadow" wait "$name" popup media >/dev/null && {
    sleep 0.5
    shoot "$style" media quickshell-popup
    for _ in $(seq 20); do
      cava_connected && break
      sleep 0.2
    done
    cava_connected || missing+=("MISS $style cava has no active link from the sink")
  } || missing+=("MISS $style media popup")
  q popup close >/dev/null
  check_blank "$style" media quickshell-popup
  sleep 0.3

  "$shadow" voxtype "$name" recording
  wait_layer quickshell-osd && "$shadow" wait "$name" osd voxtype >/dev/null && {
    shoot "$style" osd quickshell-osd
  } || missing+=("MISS $style osd")
  "$shadow" voxtype "$name" idle
  check_blank "$style" osd quickshell-osd

  # The shadow's private sink and fake backlight, set to a different level each style so the OSD always fires.
  level=$((1 + (30 + 7 * ${#shot_styles[@]}) % 100))
  shot_styles+=("$style")
  "$shadow" volume "$name" "$level" && wait_layer quickshell-osd && "$shadow" wait "$name" osd volume >/dev/null && {
    sleep 0.4
    shoot "$style" osd_volume quickshell-osd
  } || missing+=("MISS $style volume osd")
  "$shadow" wait "$name" osd closed >/dev/null || missing+=("MISS $style volume osd did not close")
  "$shadow" brightness "$name" "$level" && wait_layer quickshell-osd && "$shadow" wait "$name" osd brightness >/dev/null && {
    sleep 0.4
    shoot "$style" osd_brightness quickshell-osd
  } || missing+=("MISS $style brightness osd")
  "$shadow" wait "$name" osd closed >/dev/null || missing+=("MISS $style brightness osd did not close")
  q popup open volume >/dev/null
  wait_layer quickshell-popup && "$shadow" wait "$name" popup volume >/dev/null && {
    sleep 0.5
    shoot "$style" volume quickshell-popup
    # Capsule styles draw each row's live peaks as a wave, so a second shot must differ from the first (is_blank: under 1% of pixels changed).
    if [[ $style == metroid || $style == modern ]]; then
      sleep 0.45
      "$shadow" shot "$name" quickshell-popup --pad 4 --out "$out/${style}_volume_later.png" >/dev/null
      rc=0
      is_blank "$out/${style}_volume.png" "$out/${style}_volume_later.png" || rc=$?
      ((rc == 1)) || missing+=("MISS $style volume popup meters did not move")
    fi
  } || missing+=("MISS $style volume popup")
  q popup close >/dev/null
  check_blank "$style" volume quickshell-popup
  sleep 0.3

  q hyprvim_whichkey open "$whichkey_payload" >/dev/null
  wait_layer quickshell-whichkey && {
    sleep 0.3
    shoot "$style" whichkey quickshell-whichkey
  } || missing+=("MISS $style whichkey")
  q hyprvim_whichkey close >/dev/null
  # A frame drawer folds back over ~120 ms before its layer unmaps.
  sleep 0.3
  check_blank "$style" whichkey quickshell-whichkey
  sleep 0.3

  q clickhints open "$hints_spec" >/dev/null
  "$shadow" wait "$name" clickhints open >/dev/null && {
    sleep 0.5
    "$shadow" shot "$name" --out "$out/${style}_clickhints.png" >/dev/null || missing+=("MISS $style clickhints")
  } || missing+=("MISS $style clickhints")
  q clickhints dismiss /dev/null >/dev/null
  "$shadow" wait "$name" clickhints closed >/dev/null || missing+=("MISS $style clickhints-close")

  if is_region_style "$style"; then
    q screenshot pick pixel "" >/dev/null
    region_shot "$style" region_pixel
    sleep 0.5
    q screenshot select false "" >/dev/null
    region_shot "$style" region
    sleep 0.5
  fi
done

# The hint bar of a submap, shown by entering one. The shadow loads no keymaps, so the submap is defined here and the hint
# is sent as Submap.define does. The frame is a per-style option, set here in the shadow's own state (goldeneye on, ps1
# off); the quickshell-frame layer confirms which one drew.
hint_json="$out/hint.json"
cat >"$hint_json" <<'JSON'
{
  "name": "Windows",
  "groups": [
    { "name": "Focus", "keys": [["h", "left"], ["j", "down"], ["k", "up"], ["l", "right"]] },
    { "name": "Move", "keys": [["H", "swap left"], ["J", "swap down"], ["K", "swap up"], ["L", "swap right"]] },
    { "name": "Layout", "keys": [["f", "float"], ["m", "max"], ["s", "split"]] }
  ],
  "footer": [["Esc", "exit"], ["?", "all keys"]]
}
JSON

# hint_shot STYLE BAR_POSITION FRAME(1|0) [editor|monitor]: the frame and the bar position are set in the shadow's state files, so
# the pass does not depend on the owner's saved options. The submap hint bar is entered by submap; with `editor` it is
# the Edit Bar hint box (a drawer window with the frame, inside the fullscreen editor window without it); `monitor` is
# the same after Esc, in monitor select, where the drawer also holds the monitor map (the floating box without the frame).
hint_shot() {
  local style=$1 position=$2 framed=$3 what=${4:-submap} prefix=hintbar ns=quickshell-submap-hints
  [[ $what == editor ]] && prefix=editbar ns=quickshell-bareditor-hints
  [[ $what == monitor ]] && prefix=monbar ns=quickshell-bareditor-hints
  local tag="${prefix}_$position"
  [[ $framed == 0 ]] && tag="${prefix}_floating"
  q style set "$style" >/dev/null
  sleep 1.3
  # shellcheck disable=SC2016 # jq variables, not shell ones
  patch_state theme_options.json '.version //= 4 | .[$style].screen_frame = ($on == 1)' --arg style "$style" --argjson on "$framed"
  # shellcheck disable=SC2016 # jq variable
  # A saved per-monitor position wins over the shared one (BarLayout.effective), so those are cleared too.
  patch_state bars.json '.positions = {} | .shared.position = $p' --arg p "$position"
  # The owner's typing.json may hide the hint bars (show_hint_bars=false), which would leave every hint layer unmapped.
  patch_state typing.json '.show_hint_bars = true'
  reload_bar || missing+=("MISS $style $tag (bar did not reload)")
  q submap_hints set "$(cat "$hint_json")" >/dev/null
  local has_frame=0
  [[ -n $(layer_geom quickshell-frame) ]] && has_frame=1
  [[ $has_frame == "$framed" ]] || missing+=("MISS $style $tag (frame layer present=$has_frame, expected $framed)")
  if [[ $what == monitor ]]; then
    q bareditor open "" >/dev/null
    sleep 0.5
    "$shadow" keys "$name" -k Escape >/dev/null
  elif [[ $what == editor ]]; then q bareditor open "" >/dev/null; else sh_hyprctl dispatch "hl.dsp.submap('Windows')" >/dev/null; fi
  # Mid-grow: the open animation runs 190 ms. In monitor select the drawer first folds (120 ms) and then regrows.
  sleep 0.06
  "$shadow" shot "$name" --out "$out/${style}_${tag}_grow.png" >/dev/null || true
  if [[ $what != submap && $framed == 0 ]]; then
    # The box is part of the fullscreen editor window, so there is no layer of its own to crop to.
    sleep 0.6
    "$shadow" shot "$name" --out "$out/${style}_${tag}.png" >/dev/null || missing+=("MISS $style $tag")
  else
    wait_layer "$ns" && {
      sleep 0.5
      shoot "$style" "$tag" "$ns"
    } || missing+=("MISS $style $tag")
  fi
  if [[ $what != submap ]]; then q bareditor close >/dev/null; else sh_hyprctl dispatch "hl.dsp.submap('reset')" >/dev/null; fi
  sleep 0.3
  [[ $what != submap && $framed == 0 ]] || check_blank "$style" "$tag" "$ns"
}

echo "smoke: hint bar"
save_state
sh_hyprctl eval "hl.define_submap('Windows', function() hl.bind('Escape', hl.dsp.submap('reset')) end)" >/dev/null
hint_shot goldeneye top 1
hint_shot goldeneye bottom 1
hint_shot ps1 top 0
echo "smoke: edit bar hints"
hint_shot goldeneye top 1 editor
hint_shot goldeneye bottom 1 editor
hint_shot ps1 top 0 editor
echo "smoke: edit bar monitor select"
hint_shot goldeneye top 1 monitor
hint_shot goldeneye bottom 1 monitor
hint_shot ps1 top 0 monitor
restore_state

sheet="$out/sheet.png"
python3 - "$out" "$sheet" <<'PY'
import sys, glob, os
from PIL import Image, ImageDraw
out, sheet = sys.argv[1:3]
files = sorted(f for f in glob.glob(out + "/*.png") if not f.endswith("sheet.png"))
cell_w, cell_h, label_h, cols = 480, 340, 24, 4
rows = max(1, -(-len(files) // cols))
img = Image.new("RGB", (cols * cell_w, rows * (cell_h + label_h)), (24, 24, 28))
draw = ImageDraw.Draw(img)
for i, f in enumerate(files):
    tile = Image.open(f).convert("RGB")
    tile.thumbnail((cell_w - 8, cell_h - 8))
    x, y = (i % cols) * cell_w, (i // cols) * (cell_h + label_h)
    img.paste(tile, (x + 4, y + label_h + 4))
    draw.text((x + 6, y + 6), os.path.basename(f)[:-4], fill=(230, 230, 230))
img.save(sheet)
PY
echo "sheet: $sheet"

new=$(qlog | tail -n +"$((log_start + 1))")
echo "-- new WARN/ERROR lines"
# Qt's text-input warning fires on every layer surface that closes in a headless nested compositor.
grep -E '^ *(WARN|ERROR)' <<<"$new" | grep -v 'qt.qpa.wayland.textinput' || echo none
status=0
if grep -qE "$fail_pattern" <<<"$new"; then
  echo "smoke: log has load failures or errors; for 'X is not a type' on a folder loaded by URL, add import qs.<folder> to the loader file (see #531)" >&2
  status=1
fi
if ((${#missing[@]} > 0)); then
  printf '%s\n' "${missing[@]}"
  status=1
fi
exit "$status"
