#!/usr/bin/env bash
# Runs long jobs (dev servers, watchers) in a hidden tmux session, one window per job, from the Run menu (prefix r).
#   background.sh pick <client>          pick just recipes for the current folder and start them hidden
#   background.sh send <pane> <client>   move a pane that is already running into the hidden session
#   background.sh push <window> <client> move a whole window, splits included, into the hidden session
#   background.sh list <client>          popup to view, restart, stop or bring back jobs
#   background.sh step <n|p> <client>    next or previous session, stepping over the hidden one
#   background.sh ended <status>         called by tool.sh in the job's pane when its command exits
# rows, browse, view, foreground, restart and stop are what the list popup calls back into.
set -uo pipefail

self=$(readlink -f "${BASH_SOURCE[0]}")
tab=$'\t'
# .tmux.conf and menus/session.conf filter this session out by the same name.
session=background

say() {
  local client=$1
  tmux display-message ${client:+-c "$client"} "$2"
}

project_name() {
  local root
  root=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) || root=$1
  printf '%s\n' "${root##*/}"
}

# Prints the id of the window it made. The session starts in $HOME, never in the job's folder: repo-session.sh takes a session started in a repo for that
# repo's own session. The status bar is off because the session is only ever seen inside the list popup.
create_session() {
  tmux new-session -d -P -F '#{window_id}' -s "$session" -c "$HOME" "$@" && tmux set-option -t "=$session:" status off
}

session_exists() { tmux has-session -t "=$session" 2>/dev/null; }

start_job() {
  local name=$1 dir=$2
  shift 2
  local -a command=(env -C "$dir" "$HOME/.tmux/scripts/tool.sh" "$@")
  if session_exists; then
    tmux new-window -d -t "=$session:" -n "$name" -- "${command[@]}"
  else
    create_session -n "$name" -- "${command[@]}" >/dev/null
  fi
}

pick() {
  local client=$1 picked recipe project
  local -a started=()
  # Fails with just's own message when there is no justfile here.
  just --summary >/dev/null || return
  picked=$(mktemp)
  # just runs whatever its chooser prints, so the choice goes to a file and just is left with nothing to run.
  just --choose --chooser "${JUST_CHOOSER:-fzf --multi --preview 'just --color always --show {}'} >'$picked'"
  project=$(project_name "$PWD")
  while IFS= read -r recipe; do
    start_job "$project: $recipe" "$PWD" just "$recipe" && started+=("$recipe")
  done <"$picked"
  rm -f "$picked"
  ((${#started[@]})) && say "$client" "Running in the background: ${started[*]}"
  return 0
}

send() {
  local pane=$1 client=$2 from panes windows tool dir name placeholder=
  IFS=$tab read -r from panes windows tool dir < <(tmux display-message -p -t "$pane" \
    "#{session_name}$tab#{window_panes}$tab#{session_windows}$tab#{?@tool,#{@tool},#{pane_current_command}}$tab#{pane_current_path}")
  if [[ $from == "$session" ]]; then
    say "$client" "Already in the background"
    return
  fi
  # Taking a session's only pane would close the session, so a fresh shell takes its place.
  ((panes == 1 && windows == 1)) && tmux new-window -d -t "=$from:" -c "$dir"
  if ! session_exists; then
    placeholder=$(create_session)
  fi
  name="$(project_name "$dir"): $tool"
  if tmux break-pane -d -s "$pane" -t "=$session:" -n "$name"; then
    say "$client" "Sent to the background: $name"
  else
    say "$client" "Could not send this pane to the background"
  fi
  [[ -n $placeholder ]] && tmux kill-window -t "$placeholder"
  return 0
}

push() {
  local window=$1 client=$2 from windows auto_named tool dir placeholder=
  IFS=$tab read -r from windows auto_named tool dir < <(tmux display-message -p -t "$window" \
    "#{session_name}$tab#{session_windows}$tab#{?automatic-rename,1,0}$tab#{pane_current_command}$tab#{pane_current_path}")
  if [[ $from == "$session" ]]; then
    say "$client" "Already in the background"
    return
  fi
  # Taking a session's only window would close the session, so a fresh shell takes its place.
  ((windows == 1)) && tmux new-window -d -t "=$from:" -c "$dir"
  if ! session_exists; then
    placeholder=$(create_session)
  fi
  # A name the owner chose stays. An automatic one says only the program, which is no help in the job list.
  ((auto_named)) && tmux rename-window -t "$window" "$(project_name "$dir"): $tool"
  if tmux move-window -d -s "$window" -t "=$session:"; then
    say "$client" "Sent to the background: $(tmux display-message -p -t "$window" '#{window_name}')"
  else
    say "$client" "Could not send this window to the background"
  fi
  [[ -n $placeholder ]] && tmux kill-window -t "$placeholder"
  return 0
}

# A pane keeps its id when it moves, so a stale row in the list can name a pane that is back in a normal session.
is_job() { [[ $(tmux display-message -p -t "$1" '#{session_name}' 2>/dev/null) == "$session" ]]; }

# Moves the job's window into the session the list was opened from and selects it there.
foreground() {
  local pane=$1 client=$2 window target
  is_job "$pane" || return 0
  window=$(tmux display-message -p -t "$pane" '#{window_id}')
  target=$(tmux display-message -p -c "$client" '#{client_session}')
  if [[ $target == "$session" ]]; then
    say "$client" "Open the list from another session to bring a job there"
    return
  fi
  tmux move-window -s "$window" -t "=$target:"
}

# Pane id, then the columns the list shows.
rows() {
  tmux list-panes -s -t "=$session:" \
    -F "#{pane_id}$tab#{?@job_exit,failed (#{@job_exit}),running}$tab#{window_name}" 2>/dev/null
}

list() {
  local client=$1
  if ! session_exists; then
    say "$client" "No background jobs"
    return
  fi
  tmux display-popup -c "$client" -E -w 90% -h 90% -T " Background jobs " "'$self' browse '$client'"
}

# The keys are plain letters, so the query line is off and the owner's fzf modes are not loaded.
# --track with the pane id keeps the cursor on its job when a reload drops a row above it, so x cannot hit a neighbour.
# zero closes the popup once the last job is gone.
# The list reloads each second so a job that fails while it is open shows as failed.
browse() {
  local client=$1
  popup_tty=$(tty)
  export popup_tty
  rows | FZF_DEFAULT_OPTS='' fzf --no-input --layout=reverse --delimiter="$tab" --with-nth=2.. --track --id-nth=1 --tabstop=14 \
    --header='enter view (prefix d returns here)   f foreground   r restart   x stop   q close' \
    --preview "tmux capture-pane -p -e -S -200 -t {1}" --preview-window='down,75%,follow,border-top' \
    --bind='j:down,k:up,g:first,G:last,q:abort,esc:abort,h:abort' \
    --bind="enter:execute('$self' view {1})+reload('$self' rows)+refresh-preview" \
    --bind="l:execute('$self' view {1})+reload('$self' rows)+refresh-preview" \
    --bind="f:execute-silent('$self' foreground {1} '$client')+abort" \
    --bind="r:execute-silent('$self' restart {1})+reload('$self' rows)+refresh-preview" \
    --bind="x:execute-silent('$self' stop {1})+reload('$self' rows)" \
    --bind="every(1):reload-sync('$self' rows)+refresh-preview" \
    --bind='zero:abort'
  return 0
}

# A second tmux client inside the popup. tmux refuses to nest while TMUX is set, and without it needs the socket named.
# fzf hands its commands /dev/tty as stdin, which the tmux server cannot open, so the client gets the popup's own terminal.
view() { env -u TMUX tmux -S "${TMUX%%,*}" attach-session -t "$1" 0<>"$popup_tty" 1>&0; }

# Ctrl-C first, so a server can release its port and clean up; whatever is left after two seconds gets killed by the
# caller. remain-on-exit keeps the pane for restart, and @job_stopping keeps `ended` from reporting a failure.
interrupt() {
  local pane=$1 state
  tmux set-option -p -t "$pane" remain-on-exit on
  tmux set-option -p -t "$pane" @job_stopping 1
  # In copy mode the pane's keys go to tmux, not to the job.
  tmux send-keys -t "$pane" -X cancel 2>/dev/null
  tmux send-keys -t "$pane" C-c
  for _ in {1..20}; do
    state=$(tmux display-message -p -t "$pane" '#{pane_dead}#{@job_exit}')
    [[ $state == 0 ]] || break
    sleep 0.1
  done
}

restart() {
  local pane=$1 option
  is_job "$pane" || return 0
  interrupt "$pane"
  for option in @job_exit @job_stopping remain-on-exit; do
    tmux set-option -p -u -t "$pane" "$option"
  done
  tmux respawn-pane -k -t "$pane"
}

stop() {
  is_job "$1" || return 0
  interrupt "$1"
  tmux kill-pane -t "$1"
}

# One switch straight to the target: passing through the hidden session would make it the client's last session, and
# "Last" would then land there. The order matches switch-client -n and -p.
step() {
  local direction=$1 client=$2 current id name offset=1 i
  local -a ids=() names=()
  while IFS=$tab read -r id name; do
    ids+=("$id")
    names+=("$name")
  done < <(tmux list-sessions -O name -F "#{session_id}$tab#{session_name}")
  current=$(tmux display-message -p -c "$client" '#{client_session}')
  [[ $direction == p ]] && offset=$((${#ids[@]} - 1))
  for i in "${!names[@]}"; do
    [[ ${names[i]} == "$current" ]] && break
  done
  i=$(((i + offset) % ${#ids[@]}))
  [[ ${names[i]} == "$session" ]] && i=$(((i + offset) % ${#ids[@]}))
  tmux switch-client -c "$client" -t "${ids[i]}"
}

ended() {
  local status=$1 from stopping name client message
  [[ -n ${TMUX_PANE:-} ]] || return 0
  IFS=$tab read -r from stopping name < <(tmux display-message -p -t "$TMUX_PANE" \
    "#{session_name}$tab#{?@job_stopping,1,0}$tab#{window_name}")
  [[ $from == "$session" ]] || return 0
  ((status)) && tmux set-option -p -t "$TMUX_PANE" @job_exit "$status"
  ((stopping)) && return 0
  message="Background job finished: $name"
  ((status)) && message="Background job failed with status $status: $name (prefix r l to see it)"
  while IFS= read -r client; do
    tmux display-message -d 5000 -c "$client" "$message"
  done < <(tmux list-clients -F '#{client_name}')
}

case ${1:-} in
pick | send | push | list | step | ended | rows | browse | view | foreground | restart | stop) "$@" ;;
*)
  echo "usage: $0 pick <client> | send <pane> <client> | push <window> <client> | list <client> | step <n|p> <client> | ended <status>" >&2
  exit 2
  ;;
esac
