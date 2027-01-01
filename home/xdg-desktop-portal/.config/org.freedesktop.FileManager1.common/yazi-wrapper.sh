#!/usr/bin/env bash
# The command filemanager1-common runs for org.freedesktop.FileManager1 calls, as Claude Code's ctrl+click on a file
# link and Firefox's "Show in folder" make them: $1 is ShowFolders, ShowItems or ShowItemProperties, the rest are URIs.
# https://www.freedesktop.org/wiki/Specifications/file-manager-interface/
set -uo pipefail

method=${1-}
shift

paths=()
for uri in "$@"; do
  case $uri in
  file://*)
    path=${uri#file://}
    path=/${path#*/}
    # Literal backslashes are doubled first, so %b decodes only the percent escapes.
    path=${path//\\/\\\\}
    printf -v path '%b' "${path//\%/\\x}"
    ;;
  /*) path=$uri ;;
  *) continue ;;
  esac
  paths+=("$path")
done
((${#paths[@]})) || exit 0

# The service starts with the user session, before Hyprland has published its display to systemd.
while IFS= read -r line; do
  case $line in
  WAYLAND_DISPLAY=* | DISPLAY=* | HYPRLAND_INSTANCE_SIGNATURE=*) export "${line?}" ;;
  esac
done < <(systemctl --user show-environment 2>/dev/null)

# By process name, which a --class override does not change.
terminal_focused() {
  local pid name
  pid=$(hyprctl -j activewindow 2>/dev/null | jq -r '.pid // empty' 2>/dev/null)
  [[ -n $pid ]] && { read -r name <"/proc/$pid/comm"; } 2>/dev/null || return 1
  case $name in
  kitty | foot | ghostty | alacritty | wezterm-gui | xterm | konsole) return 0 ;;
  *) return 1 ;;
  esac
}

# A click in a terminal gets a tmux pane; one from a browser or another app gets its own window.
options=(--window)
terminal_focused && options=(--tmux)
[[ $method == ShowItemProperties ]] && options+=(--properties)

exec "$HOME/.local/bin/reveal-file" "${options[@]}" -- "${paths[@]}"
