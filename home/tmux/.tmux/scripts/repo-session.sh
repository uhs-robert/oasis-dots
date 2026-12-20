#!/usr/bin/env bash
# Repo picker for the tmux session and window menus (C-a s g, C-a w g) and for Claude in the Open menu.
# Usage: repo-session.sh open <session|window> <client> <session_id> | popup <mode> <client> <session_id>
#        | run <command> [args...] | preview <row>
# A row has three tab-separated fields: the repo folder, its label and its session name. The label
# starts with "*" when a session for the repo already exists.
set -u
self=$(readlink -f "${BASH_SOURCE[0]}")
tab=$'\t'
# shellcheck source=/dev/null
[[ -r ~/.zsh/fzf-env.sh ]] && source ~/.zsh/fzf-env.sh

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

# One list-sessions call per run, as "name<tab>path" lines.
sessions=
load_sessions() {
  sessions=$(tmux list-sessions -F "#{session_name}${tab}#{session_path}" 2>/dev/null)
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
  done <<<"$sessions"
}

# A row is path, label, session name. The label is the session name only (plus a "*" mark), so fzf
# matches on nothing else. Two repos with the same folder name get "-group" after the session name
# and " (group)" after the label, where group is the parent folder, so each has its own session.
# Repos with a session come first, each bucket sorted by label.
list_rows() {
  local d name label mark i group
  local -a dirs=() names=() with=() without=()
  local -A count=()
  load_sessions
  while IFS= read -r d; do
    name=$(repo_session_name "$d")
    [[ -n $name ]] || continue
    dirs+=("$d")
    names+=("$name")
    count[$name]=$((${count[$name]:-0} + 1))
  done < <(repo_folders | sort -u)
  for i in "${!dirs[@]}"; do
    d=${dirs[i]} name=${names[i]}
    label=$name
    if ((${count[$name]} > 1)); then
      group=$(repo_session_name "$(dirname "$d")")
      label+=" ($(basename "$(dirname "$d")"))"
      name+="-$group"
    fi
    mark=' '
    [[ -n $(session_for "$name" "$d") ]] && mark='*'
    if [[ $mark == '*' ]]; then
      with+=("$d${tab}$mark $label${tab}$name")
    else
      without+=("$d${tab}$mark $label${tab}$name")
    fi
  done
  {
    printf '%s\n' "${with[@]}" | sort -t"$tab" -k2,2
    printf '%s\n' "${without[@]}" | sort -t"$tab" -k2,2
  } | grep .
}

row_path() { printf '%s\n' "${1%%"$tab"*}"; }
row_name() { printf '%s\n' "${1##*"$tab"}"; }

preview_row() {
  local d name sess
  d=$(row_path "$1")
  name=$(row_name "$1")
  load_sessions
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
  local d name sess
  local -a c=()
  d=$(row_path "$1")
  name=$(row_name "$1")
  [[ -n ${2:-} ]] && c=(-c "$2")
  load_sessions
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
  tmux new-window -t "$2:" -c "$(row_path "$1")" -n "$(row_name "$1")"
}

popup() {
  local mode=$1 client=$2 session_id=$3 pick
  declare -F load_fzf_env >/dev/null && load_fzf_env
  pick=$(list_rows | fzf --delimiter="$tab" --with-nth=2 --no-sort --height=100% --prompt='repo > ' \
    --preview "'$self' preview {}" --preview-window=right:60%:border-left) || exit 0
  [[ -n $pick ]] || exit 0
  if [[ $mode == window ]]; then
    window_row "$pick" "$session_id"
  else
    go_row "$pick" "$client"
  fi
}

# Runs inside the pane the Open menu made: picks a repo, then starts the command in it. The first row is the
# pane's own folder (a worktree included). The explicit esc bind overrides the owner's fzf options, which turn Esc
# into a mode switch. Esc starts nothing and exits 0, so the pane closes without a message.
run_in_repo() {
  local pick d
  declare -F load_fzf_env >/dev/null && load_fzf_env
  pick=$({
    printf '%s\t  . %s (this folder)\t%s\n' "$PWD" "${PWD##*/}" "$(repo_session_name "$PWD")"
    list_rows
  } | fzf --delimiter="$tab" --with-nth=2 --no-sort --height=100% --prompt='repo > ' \
    --bind=esc:abort \
    --preview "'$self' preview {}" --preview-window=right:60%:border-left) || exit 0
  [[ -n $pick ]] || exit 0
  cd -- "$(row_path "$pick")" || exit 1
  exec "$@"
}

# display-popup does not expand formats in its command, so the menus pass the ids through run-shell,
# which does.
open_popup() {
  tmux display-popup -c "$2" -E -w 80% -h 80% -T " repo " "'$self' popup '$1' '$2' '$3'"
}

case ${1:-} in
open) open_popup "$2" "$3" "$4" ;;
popup) popup "$2" "$3" "$4" ;;
run)
  shift
  (($#)) || exit 2
  run_in_repo "$@"
  ;;
preview) preview_row "$2" ;;
*)
  echo "usage: $0 open|popup <session|window> <client> <session_id> | run <command...> | preview <row>" >&2
  exit 2
  ;;
esac
