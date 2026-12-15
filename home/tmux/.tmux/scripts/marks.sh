#!/usr/bin/env bash
# Named pane marks for tmux, stored as global options @mark_<letter> = pane id.
#   marks.sh jump <client>   menu of live marks; a mark's letter jumps to its pane
#   marks.sh clear           drop every named mark and tmux's own marked pane
set -euo pipefail

list_marks() {
    tmux show-options -g 2>/dev/null | sed -n 's/^@mark_\(.\) "\{0,1\}\([^"]*\)"\{0,1\}$/\1 \2/p'
}

jump() {
    local client=$1 menu_items=() letter pane_id label live_panes
    live_panes=" $(tmux list-panes -a -F '#{pane_id}' | tr '\n' ' ') "
    while read -r letter pane_id; do
        # A mark outlives its pane, so drop marks whose pane is gone. display-message cannot tell: it still
        # succeeds on a missing target, so membership in the live pane list decides.
        if [[ $live_panes != *" $pane_id "* ]]; then
            tmux set-option -gu "@mark_$letter"
            continue
        fi
        label=$(tmux display-message -p -t "$pane_id" '#{session_name}:#{window_index} #{window_name} - #{pane_current_command}')
        menu_items+=("$letter  $label" "$letter" "switch-client -c '$client' -t '$pane_id'")
    done < <(list_marks)

    if ((${#menu_items[@]} == 0)); then
        tmux display-message -c "$client" "No marks. Set one with prefix m m"
        return
    fi
    tmux display-menu -c "$client" -T "#[fg=#{@thm_secondary},align=centre,bold]Jump to mark" -x R -y P "${menu_items[@]}"
}

clear_marks() {
    local letter _
    while read -r letter _; do
        tmux set-option -gu "@mark_$letter"
    done < <(list_marks)
    tmux select-pane -M
    tmux display-message "Marks cleared"
}

case "${1:-}" in
    jump) jump "${2:?client name required}" ;;
    clear) clear_marks ;;
    *) echo "usage: marks.sh jump <client> | clear" >&2; exit 2 ;;
esac
