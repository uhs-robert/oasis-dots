#!/usr/bin/env bash
# Opens a pane's whole scrollback in nvim, at the last line, in a popup. The file is deleted when nvim exits.
#   scrollback.sh <pane id> <client name>
# display-popup does not expand formats in its command, so the bind passes the ids through run-shell, which does.
set -euo pipefail

pane_id=${1:?pane id required}
client=${2:?client name required}
history_file=$(mktemp --suffix=.txt)

# -J joins wrapped lines; the blank screen rows below the prompt are trimmed so + lands on real output.
tmux capture-pane -p -J -S - -t "$pane_id" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' >"$history_file"
title=" Scrollback: $(tmux display-message -p -t "$pane_id" '#{pane_current_command}') "
tmux display-popup -c "$client" -E -w 90% -h 90% -T "$title" "nvim + '$history_file'; rm -f '$history_file'"
