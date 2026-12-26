#!/usr/bin/env bash
# Sourced by the demo scripts that shoot a shadow bar. The caller sets `repo`, `name` and `shadow_home`, and defines `die`.
# shellcheck disable=SC2154 # those three come from the caller

shadow_sh=$repo/.claude/skills/shadow/shadow.sh

shadow() { "$shadow_sh" "$@"; }
ipc() { shadow ipc "$name" "$@" >/dev/null; }

set_style() {
  ipc style set "$1"
  sleep 1.5
  [[ $(shadow ipc "$name" style get) == "$1" ]] || die "style $1 did not apply"
}

open_popup() {
  ipc popup open "$1"
  shadow wait "$name" popup "$1" --timeout 10
  # The state IPC reports the frame drawn; charts and meters still ease in after it.
  sleep 1.2
}

close_popup() {
  ipc popup close
  shadow wait "$name" popup closed
}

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
