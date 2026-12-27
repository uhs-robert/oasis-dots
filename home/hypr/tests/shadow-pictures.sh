#!/usr/bin/env bash
# Tests `demo/style-pictures.sh`: that it takes down only a shadow its own `up` brought up, including when a signal
# arrives during `up`, and how it puts a picture together or keeps the old one. The script runs from a fake checkout
# whose shadow.sh records its calls and draws flat stand-in shots, so no shadow or Hyprland is involved.
set -u
# Job control, so that a background run has its own process group and does not start with INT ignored.
set -m

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
checkout_root=$(git -C "$here" rev-parse --show-toplevel) || exit 1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failures=0
fail() {
  failures=$((failures + 1))
  echo "FAIL $*" >&2
}

fake=$work/checkout
skill=$fake/.claude/skills/shadow
qs=$fake/home/quickshell/.config/quickshell
mkdir -p "$fake/demo" "$skill" "$qs/theme"
cp "$checkout_root"/demo/{style-pictures,shadow-lib}.sh "$fake/demo/"
cp "$checkout_root/.claude/skills/shadow/is-blank.sh" "$skill/"
echo 'readonly property var order: ["oasis", "neovim"]' >"$qs/theme/Style.qml"
# `style set` fails under STYLE_FAILS, which ends a run soon after a successful `up`.
cat >"$skill/shadow.sh" <<'STUB'
#!/usr/bin/env bash
echo "$1" >>"$CALLS"
base=$XDG_CACHE_HOME/dotfiles/shadow/stylepic
case $1 in
status)
  [[ -z ${REAPS:-} ]] || echo "shadow: reaping 'old', idle 300 min"
  echo "$2: ${STATE:-down}"
  ;;
up)
  : >"$CALLS.up"
  sleep "${UP_SECONDS:-0}"
  rm -rf "$base"
  mkdir -p "$base"/{logs,home/.local/state/quickshell,qs/features/weather,qs/styles/oasis,qs/styles/neovim}
  cp "$FIXTURE" "$base/qs/features/weather/"
  : >"$base/qs/styles/oasis/tokens.js"
  echo 'bar_lualine: true,' >"$base/qs/styles/neovim/tokens.js"
  : >"$base/qs/shell.qml"
  echo 'Configuration Loaded' >"$base/logs/qs.log"
  # Stands in for Quickshell reloading once shell.qml changes.
  (
    for _ in $(seq 200); do
      [[ ! -s $base/qs/shell.qml ]] || { echo 'Configuration Loaded' >>"$base/logs/qs.log" && break; }
      sleep 0.05
    done
  ) >/dev/null 2>&1 &
  # The real `up` ends by saying where the bar came from.
  echo "shadow: up" >&2
  exit "${UP_STATUS:-0}"
  ;;
ipc)
  case "$3 $4" in
  "style set") [[ -z ${STYLE_FAILS:-} ]] && echo "$5" >"$base/style" ;;
  "style get") cat "$base/style" ;;
  "popup open") : >"$base/popup" ;;
  "popup close") rm "$base/popup" ;;
  "weather preview") echo ok ;;
  "weather previewing") echo "${PREVIEWING-base}" ;;
  # The first OSD_FADES answers find the OSD on its way out.
  "osd state")
    echo . >>"$base/asked"
    if (($(wc -l <"$base/asked") <= ${OSD_FADES:-0})); then echo "closing volume"; else echo "open volume"; fi
    ;;
  esac
  ;;
wait)
  [[ "$3 $4" != "${FAIL_WAIT:-}" ]] || exit 1
  [[ "$3 $4" != "osd volume" ]] || : >"$base/osd"
  [[ "$3 $4" != "osd closed" ]] || rm -f "$base/osd"
  ;;
hyprctl)
  echo '{"m": {"levels": {"2": [
    {"namespace": "quickshell", "x": 0, "y": 0, "w": 1920, "h": 34},
    {"namespace": "quickshell-popup", "x": 1560, "y": 34, "w": 360, "h": 866},
    {"namespace": "quickshell-osd", "x": 794, "y": 875, "w": 332, "h": 133}]}}}'
  ;;
shot)
  cp "$base/home/.local/state/quickshell/bars.json" "$base/bars.$(<"$base/style").json"
  menu='' osd=''
  [[ ! -e $base/popup || -n ${NO_MENU:-} ]] || menu=1
  [[ ! -e $base/osd || -n ${NO_OSD:-} ]] || osd=1
  python3 - "$4" "$menu" "$osd" <<'PY'
import sys
from PIL import Image
path, menu, osd = sys.argv[1:]
image = Image.new("RGB", (1920, 1080), (20, 20, 20))
image.paste((200, 200, 200), (1700, 5, 1900, 25))
if menu:
    image.paste((0, 0, 250), (1560, 34, 1920, 900))
if osd:
    image.paste((250, 0, 0), (794, 875, 1126, 998))
image.save(path)
PY
  ;;
esac
STUB
chmod +x "$skill/shadow.sh"

# The copied script reaches the shadow's HOME under the cache.
export CALLS=$work/calls XDG_CACHE_HOME=$work/cache
export FIXTURE=$checkout_root/home/quickshell/.config/quickshell/features/weather/WeatherFixture.js
pictures() {
  : >"$CALLS"
  rm -f "$CALLS.up"
  "$fake/demo/style-pictures.sh" --out "$work/out" "$@" >"$work/log" 2>&1
}
calls() { tr '\n' ' ' <"$CALLS"; }

STATE=up pictures
[[ $(calls) == "status " ]] || fail "a shadow that is already up was touched: $(calls)"
UP_STATUS=1 pictures
[[ $(calls) == "status up " ]] || fail "a failed up was followed by: $(calls)"
REAPS=1 STYLE_FAILS=1 pictures
[[ $(calls) == "status up ipc ipc down " ]] || fail "a reap message stopped the run, or its own shadow stayed up: $(calls)"

# A caller that runs the tests in the background leaves INT ignored, which the script could then not trap.
with_int=(env --default-signal=INT)

# signalled SIGNAL TARGET_PREFIX EXIT_STATUS: the signal lands while `up` runs, on the script or on its process group.
signalled() {
  local signal=$1 group=$2 want=$3 pid status=0
  : >"$CALLS"
  rm -f "$CALLS.up"
  UP_SECONDS=1 "${with_int[@]}" "$fake/demo/style-pictures.sh" --out "$work/out" >"$work/log" 2>&1 &
  pid=$!
  for _ in $(seq 100); do
    [[ -e $CALLS.up ]] && break
    sleep 0.05
  done
  kill "-$signal" -- "$group$pid"
  wait "$pid" || status=$?
  ((status == want)) || fail "$signal during up exited $status, not $want"
  [[ $(calls) == "status up down " ]] || fail "$signal during up left: $(calls)"
}
signalled TERM "" 143
signalled INT - 130
signalled HUP - 143

# The signal also kills whatever reads the script's output, so nothing written after it can arrive.
: >"$CALLS"
rm -f "$CALLS.up"
UP_SECONDS=1 "${with_int[@]}" "$fake/demo/style-pictures.sh" --out "$work/out" 2>&1 | cat >"$work/log" &
for _ in $(seq 100); do
  [[ -e $CALLS.up ]] && break
  sleep 0.05
done
kill -INT -- "-$(jobs -p %%)"
wait
[[ $(calls) == "status up down " ]] || fail "INT during up with piped output left: $(calls)"

if ! python3 -c 'import PIL' 2>/dev/null; then
  echo "skip: the picture cases need python3 with PIL"
else
  # The script's own pauses are for a real bar's animations.
  mkdir -p "$work/bin"
  printf '#!/bin/sh\nexec %s 0.02\n' "$(command -v sleep)" >"$work/bin/sleep"
  chmod +x "$work/bin/sleep"
  PATH=$work/bin:$PATH
  pictures || fail "a good run failed: $(<"$work/log")"
  shadow_base=$XDG_CACHE_HOME/dotfiles/shadow/stylepic
  python3 - "$work/out" <<'PY' || fail "the picture is not the menu's upper part with the OSD beside it"
import sys
from PIL import Image
image = Image.open(sys.argv[1] + "/oasis.webp").convert("RGB")
assert image.size == (1024, 576), image.size
# The menu's left edge is at 1560 - (1920 - 1024) and the OSD is centred in the room left of it, below the bar.
assert image.getpixel((670, 300)) == (0, 0, 250), "menu"
assert image.getpixel((166, 244)) == (250, 0, 0), "OSD position"
assert image.getpixel((165, 244)) == (20, 20, 20), "OSD position"
assert image.getpixel((670, 575))[2] < 40, "no fade at the bottom"
assert image.getpixel((670, 520)) == (0, 0, 250), "the fade reaches too high"
PY
  [[ $(jq -r .shared.place.clock "$shadow_base/bars.oasis.json") == hidden ]] || fail "the cut centre clock stayed"
  [[ $(jq -r .shared.place.clock "$shadow_base/bars.neovim.json") == center ]] || fail "a lualine bar lost its clock"

  # The preview shows what the script appended to the shadow's fixture.
  if command -v node >/dev/null; then
    node - "$shadow_base/qs/features/weather/WeatherFixture.js" <<'JS' || fail "the forecast is not 2 pm at the made-up place"
const vm = require("vm");
const fixture = vm.createContext({});
vm.runInContext(require("fs").readFileSync(process.argv[2], "utf8").replace(/^\.pragma library$/m, ""), fixture);
const shown = {};
const ok = fixture.apply("base", shown, false, Date.now())
    && shown.location_name === "Kokiri Forest" && shown.current.is_day === 1 && shown.has_data
    && new Date(Date.now() + shown.utc_offset * 1000).getUTCHours() === 14
    && new Date(shown.hours[0].dt).getUTCHours() === 14;
process.exit(ok ? 0 : 1);
JS
  fi

  OSD_FADES=1 pictures oasis || fail "one OSD that was going away was not shot again: $(<"$work/log")"
  [[ $(wc -l <"$shadow_base/asked") == 2 ]] || fail "the OSD shot was not checked and taken again"

  # kept WHAT: a run under the given environment fails and leaves the old picture, with nothing beside it.
  kept() {
    echo old >"$work/out/oasis.webp"
    ! pictures oasis || fail "$1 did not fail the run"
    [[ $(<"$work/out/oasis.webp") == old ]] || fail "$1 replaced the old picture"
    [[ -z $(compgen -G "$work/out/.partial-*") ]] || fail "$1 left a partial file"
    [[ $(calls) == *"down " ]] || fail "$1 left the shadow up: $(calls)"
  }
  NO_MENU=1 kept "a Weather menu that did not show"
  NO_OSD=1 kept "an OSD that did not show"
  OSD_FADES=99 kept "an OSD that was always going away"
  FAIL_WAIT="popup weather" kept "a Weather menu that never opened"
  FAIL_WAIT="osd volume" kept "an OSD that never opened"
  PREVIEWING="" kept "a forecast that was gone"
fi

((failures == 0)) || exit 1
echo "ok: style-pictures takes down only its own shadow and keeps the old picture on a bad shot"
