#!/usr/bin/env bash
# Opens cliamp in a floating pane, or jumps to the one already running. Closing its pane stops the music,
# so a second copy would only fight the first one for the audio device.
#   cliamp.sh <pane id> <client name>   (the pane the menu was opened from)
set -euo pipefail

origin_pane=${1:?pane id required}
client=${2:?client name required}

# The pane runs cliamp under tool.sh, so its command reads bash; a pane option tags it instead.
existing_pane=$(tmux list-panes -a -F '#{pane_id} #{@tool}' | awk '$2 == "cliamp" { print $1; exit }')
if [[ -n $existing_pane ]]; then
    tmux switch-client -c "$client" -t "$existing_pane"
else
    new_pane=$(tmux new-pane -P -F '#{pane_id}' -t "$origin_pane" -c "$(tmux display-message -p -t "$origin_pane" '#{pane_current_path}')" -X 10% -Y 10% -x 80% -y 80% -T cliamp ~/.tmux/scripts/tool.sh cliamp)
    tmux set-option -p -t "$new_pane" @tool cliamp
fi
