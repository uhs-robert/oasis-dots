#!/usr/bin/env bash
# Repo picker for the tmux session and window menus (C-a s g, C-a w g).
# Usage: repo-session.sh open <session|window> <client> <session_id> | popup <mode> <client> <session_id>
#        | list | preview <row> | go <row> [client] | window <row> <session_id>
# A row is two tab-separated fields: the repo folder path and its label. The label starts with
# "*" when a session for the repo already exists.
set -u
self=$(readlink -f "${BASH_SOURCE[0]}")
tab=$'\t'

# Session name is the folder name, lowercased, reduced to [a-z0-9_-], no leading - or _.
repo_session_name() {
  local n=${1##*/}
  n=${n,,}
  n=${n//[^a-z0-9_-]/-}
  while [[ $n == [-_]* ]]; do n=${n#?}; done
  printf '%s\n' "$n"
}

# <root>/<group>/<name> with a .git directory (a worktree has a .git file, so it is skipped),
# plus ~/dotfiles.
repo_folders() {
  local root=${GITHUB_DIR:-$HOME/Development} d
  [[ -d $HOME/dotfiles/.git ]] && printf '%s\n' "$HOME/dotfiles"
  for d in "$root"/*/*/; do [[ -d ${d}.git ]] && printf '%s\n' "${d%/}"; done
}

# The session for a repo folder: one with its name, else one started in the folder. Prints the
# session name, or nothing.
session_for() {
  local name=$1 d=$2 sname spath
  while IFS="$tab" read -r sname spath; do
    if [[ $sname == "$name" || $spath == "$d" ]]; then
      printf '%s\n' "$sname"
      return
    fi
  done < <(tmux list-sessions -F "#{session_name}${tab}#{session_path}" 2>/dev/null)
}

# Label is the session name only, so fzf matches on nothing else. Two repos with the same name
# get " (group)" after it, where group is the parent folder. Repos with a session come first.
list_rows() {
  local d name mark i
  local -a dirs=() names=() with=() without=()
  local -A count=()
  while IFS= read -r d; do
    name=$(repo_session_name "$d")
    [[ -n $name ]] || continue
    dirs+=("$d")
    names+=("$name")
    count[$name]=$((${count[$name]:-0} + 1))
  done < <(repo_folders | sort -u)
  for i in "${!dirs[@]}"; do
    d=${dirs[i]} name=${names[i]}
    mark=' '
    [[ -n $(session_for "$name" "$d") ]] && mark='*'
    ((${count[$name]} > 1)) && name+=" ($(basename "$(dirname "$d")"))"
    if [[ $mark == '*' ]]; then
      with+=("$d${tab}$mark $name")
    else
      without+=("$d${tab}$mark $name")
    fi
  done
  printf '%s\n' "${with[@]}" "${without[@]}" | grep .
}

preview_row() {
  local d=${1%%"$tab"*} name sess
  name=$(repo_session_name "$d")
  sess=$(session_for "$name" "$d")
  if [[ -n $sess ]]; then
    printf 'session: %s (exists)\n' "$sess"
  else
    printf 'session: none, Enter creates "%s"\n' "$name"
  fi
  printf '\n'
  git -C "$d" status -sb --porcelain 2>&1 | head -15 | sed 's/^/  /'
  printf '\n'
  git -C "$d" log --oneline --color=always -n 5 2>/dev/null
}

go_row() {
  local d=${1%%"$tab"*} name sess
  local -a c=()
  [[ -n ${2:-} ]] && c=(-c "$2")
  name=$(repo_session_name "$d")
  sess=$(session_for "$name" "$d")
  if [[ -z $sess ]]; then
    # has-session first: a session made since the list was drawn must not fail the create.
    tmux has-session -t "=$name" 2>/dev/null || tmux new-session -d -s "$name" -c "$d"
    sess=$name
  fi
  tmux switch-client "${c[@]}" -t "=$sess"
}

# Always a new window, even when the repo already has one here. -n also stops automatic-rename.
window_row() {
  local d=${1%%"$tab"*} session_id=$2
  tmux new-window -t "$session_id:" -c "$d" -n "$(repo_session_name "$d")"
}

# Always read the opts from fzf.zsh: the tmux server's inherited FZF_DEFAULT_OPTS is missing in a
# popup or stale when the server outlives a config change. -f skips zshrc and plugins.
load_fzf_opts() {
  local out
  out=$(zsh -fc 'source ~/.zsh/fzf.zsh && print -r -- "$ESCDELAY" && print -r -- "$FZF_DEFAULT_OPTS"') || return
  export ESCDELAY=${out%%$'\n'*}
  export FZF_DEFAULT_OPTS=${out#*$'\n'}
}

popup() {
  local mode=$1 client=$2 session_id=$3 pick
  load_fzf_opts
  pick=$(list_rows | fzf --delimiter="$tab" --with-nth=2 --no-sort --height=100% --prompt='repo > ' \
    --preview "'$self' preview {}" --preview-window=right:60%:border-left) || exit 0
  [[ -n $pick ]] || exit 0
  if [[ $mode == window ]]; then
    window_row "$pick" "$session_id"
  else
    go_row "$pick" "$client"
  fi
}

# display-popup does not expand formats in its command, so the menus pass the ids through run-shell,
# which does.
open_popup() {
  tmux display-popup -c "$2" -E -w 80% -h 80% -T " repo " "'$self' popup '$1' '$2' '$3'"
}

case ${1:-} in
open) open_popup "$2" "$3" "$4" ;;
popup) popup "$2" "$3" "$4" ;;
list) list_rows ;;
preview) preview_row "$2" ;;
go) go_row "$2" "${3:-}" ;;
window) window_row "$2" "$3" ;;
*)
  echo "usage: $0 open|popup <session|window> <client> <session_id> | list | preview <row> | go <row> [client] | window <row> <session_id>" >&2
  exit 2
  ;;
esac
