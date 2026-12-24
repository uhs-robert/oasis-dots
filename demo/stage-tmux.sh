#!/usr/bin/env bash
# demo/stage-tmux.sh
# The showcase's terminal stage, rooted in this repo: `dotfiles` (Neovim's dashboard), `files` (yazi on `home/`),
# `agent` (Claude Code on Sonnet), and `monitor` (btop) and `git` (lazygit) for the layout beat. The Demo launcher
# session opens a kitty on each. The tmux sessions are named `demo-<session>`.
#
#   stage-tmux.sh <session>   create the session if it is missing, then attach
#   stage-tmux.sh kill        end every session this script created

set -euo pipefail

repo_dir=$(dirname -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")")
DEMO_AGENT_CMD=${DEMO_AGENT_CMD:-claude --model sonnet}

# The default server also holds the owner's own sessions (keeptabs only sees the agent there), so a session is
# attached or killed only if it carries the mark set at its creation.
stage_mark=@oasis_demo

is_stage_session() { [[ $(tmux show-options -qv -t "=$1:" "$stage_mark" 2>/dev/null) == 1 ]]; }

# Each app gets a one-pane session so `kill` closes its kitty window without kitty's close prompt. Session names
# lead the kitty window titles (tmux.conf starts the title with '#S'), which the overview beat searches for; keep
# them unique among open windows.
ensure_app() {
  local session=$1 dir=$2 cmd=$3
  if ! tmux has-session -t "=$session" 2>/dev/null; then
    tmux new-session -d -s "$session" -n "$session" -c "$dir" "$cmd" \; set-option -t "=$session:" "$stage_mark" 1
  fi
  is_stage_session "$session" && return 0
  echo "stage-tmux.sh: tmux session $session exists and is not the demo's; rename or close it" >&2
  exit 1
}

case ${1:-} in
dotfiles | files | agent | monitor | git)
  session=demo-$1
  case $1 in
  # OASIS_DEMO keeps the dashboard's recent files and projects (personal paths) off camera.
  dotfiles) ensure_app "$session" "$repo_dir" "OASIS_DEMO=1 nvim" ;;
  # yazi opens on the Stow packages rather than the repo root, which holds untracked notes.
  files) ensure_app "$session" "$repo_dir/home" yazi ;;
  agent) ensure_app "$session" "$repo_dir" "$DEMO_AGENT_CMD" ;;
  monitor) ensure_app "$session" "$repo_dir" btop ;;
  git) ensure_app "$session" "$repo_dir" lazygit ;;
  esac
  exec tmux attach -t "=$session"
  ;;
kill)
  for session in dotfiles files agent monitor git; do
    ! is_stage_session "demo-$session" || tmux kill-session -t "=demo-$session"
  done
  ;;
*)
  echo "usage: stage-tmux.sh dotfiles|files|agent|monitor|git|kill" >&2
  exit 2
  ;;
esac
