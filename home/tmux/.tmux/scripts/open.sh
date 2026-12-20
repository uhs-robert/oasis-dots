#!/usr/bin/env bash
# Opens a tool from a tmux menu, as a floating pane or as a split beside the pane the menu came from.
#   open.sh <float|pane> <origin pane id> <client name> <title> <"x y w h" in percent> [--cwd] [--once] -- <command> [args...]
# --cwd starts in the origin pane's folder. --once jumps to the pane already running the title instead of
# starting a second copy (cliamp: two would fight for the audio device).
# The menus pass pane ids, never paths: a path with a quote or a $ would break the run-shell command line.
set -uo pipefail

mode=${1:?mode required} origin=${2:?origin pane required} client=${3:-} title=${4:?title required}
geometry=${5:?geometry required}
shift 5
want_cwd=0 once=0
while (($#)); do
  case $1 in
  --cwd) want_cwd=1 ;;
  --once) once=1 ;;
  --)
    shift
    break
    ;;
  *) break ;;
  esac
  shift
done
(($#)) || exit 2

say() { tmux display-message ${client:+-c "$client"} "$1"; }

launch() {
  local -a cwd=() geo
  read -r -a geo <<<"$geometry"
  ((want_cwd)) && cwd=(-c "$(tmux display-message -p -t "$origin" '#{pane_current_path}')")
  if [[ $mode == pane ]]; then
    tmux split-window -hf -P -F '#{pane_id}' -t "$origin" "${cwd[@]}" -- ~/.tmux/scripts/tool.sh --name "$title" "$@"
  else
    tmux new-pane -P -F '#{pane_id}' -t "$origin" "${cwd[@]}" -X "${geo[0]}%" -Y "${geo[1]}%" -x "${geo[2]}%" -y "${geo[3]}%" \
      -T "$title" -- ~/.tmux/scripts/tool.sh --name "$title" "$@"
  fi
}

start() {
  local new
  if ! new=$(launch "$@" 2>&1); then
    say "open $title: $new"
    return 1
  fi
  tmux set-option -p -t "$new" @tool "$title"
  [[ $mode == pane ]] && tmux select-pane -t "$new" -T "$title"
  return 0
}

if ((once)); then
  # The check and the start sit under one lock, so a double press cannot start two copies.
  lock=${XDG_RUNTIME_DIR:-/tmp}/tmux-open-$(id -u)-$(printf '%s' "${TMUX%%,*}" | cksum | cut -d' ' -f1)-$title.lock
  exec 9>"$lock"
  flock 9
  # The @tool pane option tags the pane with the title, whatever name the running tool gives itself.
  existing=$(tmux list-panes -a -F '#{pane_id} #{@tool}' | awk -v t="$title" '$2 == t { print $1; exit }')
  if [[ -n $existing ]]; then
    tmux switch-client ${client:+-c "$client"} -t "$existing"
    exit 0
  fi
fi
start "$@"
