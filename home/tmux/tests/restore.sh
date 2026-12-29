#!/usr/bin/env bash
# Tests .tmux/scripts/restore.sh with the real tmux-resurrect against tmux servers of its own: a scratch HOME, socket
# folder and runtime dir, a stub `claude` and a stub `tmuxifier`. A `tmux` ahead of the real one on PATH refuses to run
# outside the scratch folder, so no call, the plugin's included, can reach a live server.
#
#   home/tmux/tests/restore.sh [case...]
# shellcheck disable=SC2016  # the shells and tmux under test expand these
set -u

here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
script=$(realpath "$here/../.tmux/scripts/restore.sh")
installed_plugin=$HOME/.tmux/plugins/tmux-resurrect
real_tmux=$(command -v tmux) || {
  echo "the restore tests need tmux" >&2
  exit 1
}
unset TMUX TMUX_PANE CLAUDE_CONFIG_DIR XDG_DATA_HOME TMUXIFIER_LAYOUT_PATH
base_path=$PATH
scratch=$(mktemp -d) || exit 1
tab=$'\t'
failures=0
case_name=setup
case_number=0
terminals=()

fail() {
  failures=$((failures + 1))
  echo "FAIL $case_name: $*" >&2
}

stop_servers() {
  local socket pid
  for socket in "$scratch"/*/sock/tmux-*/default; do
    [[ -S $socket ]] && pid=$("$real_tmux" -N -S "$socket" display-message -p '#{pid}' 2>/dev/null) && kill -9 "$pid"
  done
  for pid in ${terminals[@]+"${terminals[@]}"}; do kill "$pid" 2>/dev/null; done
  terminals=()
}
trap 'stop_servers; rm -rf "${scratch:?}"' EXIT

# The plugin is not in the repo. Without an installed copy the tests fetch the commit the script was written against.
plugin=$scratch/tmux-resurrect
if [[ -x $installed_plugin/scripts/save.sh ]]; then
  cp -R "$installed_plugin" "$plugin"
else
  git init -q "$plugin" &&
    git -C "$plugin" fetch -q --depth 1 https://github.com/tmux-plugins/tmux-resurrect cff343cf9e81983d3da0c8562b01616f12e8d548 &&
    git -C "$plugin" checkout -q FETCH_HEAD
fi
if [[ ! -x $plugin/scripts/save.sh ]]; then
  echo "tmux-resurrect is neither installed nor reachable" >&2
  exit 1
fi

mkdir "$scratch/bin"
# before_tmux arms it: the first call with that word among its arguments runs a script first.
cat >"$scratch/bin/tmux" <<STUB
#!/usr/bin/env bash
case \${TMUX_TMPDIR-} in "$scratch"/*) ;; *) echo "test tmux called outside the scratch folder" >&2; exit 99 ;; esac
case \${TMUX-} in "" | "$scratch"/*) ;; *) echo "test tmux called with a foreign TMUX" >&2; exit 99 ;; esac
hook=\$HOME/on-tmux
if [[ -e \$hook && " \$* " == *" \$(cat "\$hook.word") "* ]]; then
  mv "\$hook" "\$hook.ran" && bash "\$hook.ran"
fi
exec "$real_tmux" "\$@"
STUB
# Registers as Claude does, and logs its folder and arguments.
cat >"$scratch/bin/claude" <<'STUB'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >>"$HOME/claude.log"
[[ -e $HOME/claude-start-secs ]] && sleep "$(cat "$HOME/claude-start-secs")"
jq -n --arg id "$2" --arg cwd "$PWD" --argjson pid $$ --arg start "$(sed 's/.*) //' /proc/$$/stat | cut -d' ' -f20)" \
  '{pid: $pid, procStart: $start, sessionId: $id, cwd: $cwd, name: ("chat " + $id[0:4]), kind: "interactive"}' \
  >"$HOME/.claude/sessions/$$.json"
while read -r _; do :; done
STUB
cat >"$scratch/bin/tmuxifier" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$HOME/tmuxifier.log"
tmux new-session -d -s "$2" -n from-layout
exec tmux attach-session -t "=$2"
STUB
# Prints the pid of this case's own run of the script with the given arguments. HOME tells it from another test run's.
cat >"$scratch/bin/script-pid" <<STUB
#!/usr/bin/env bash
for pid in \$(pgrep -f "^(/usr/bin/env )?bash $script \$*\\$"); do
  grep -qzxF "HOME=\$HOME" "/proc/\$pid/environ" 2>/dev/null && echo "\$pid" && break
done
STUB
chmod +x "$scratch"/bin/*

start_case() {
  stop_servers
  wait 2>/dev/null
  case_name=$1
  # Short, since a socket path has a limit of 107 characters.
  case_number=$((case_number + 1))
  root=$scratch/$case_number
  mkdir -p "$root"/{home/.tmux/plugins,home/.claude/sessions,home/.claude/projects/p,home/.tmuxifier/layouts,sock,run,proj/{two,lower}}
  ln -s "$plugin" "$root/home/.tmux/plugins/tmux-resurrect"
  export HOME=$root/home TMUX_TMPDIR=$root/sock XDG_RUNTIME_DIR=$root/run PATH="$scratch/bin:$base_path"
  export TMUX_RESTORE_READY_SECS=8 TERM=xterm-256color
  state=$HOME/.local/share/tmux/restore
  cat >"$HOME/.tmux.conf" <<'CONF'
set -g base-index 1
set -g pane-base-index 1
set -g renumber-windows on
set -g default-shell /bin/zsh
CONF
  printf 'PS1="ready> "\nPATH=%q:$PATH\n' "$scratch/bin" >"$HOME/.zshrc"
  : >"$HOME/claude.log"
}

until_true() { # <seconds> <command...>
  local end=$((SECONDS + $1))
  shift
  while ! "$@" &>/dev/null; do
    ((SECONDS < end)) || return 1
    sleep 0.1
  done
}
same() { [[ $2 == "$3" ]] || fail "$1: got '$2', want '$3'"; }

make_session() { # two windows, the second split with its lower pane active
  tmux new-session -d -s "$1" -n "$1-one" -c "$root/proj"
  tmux new-window -t "=$1:" -n "$1-two" -c "$root/proj/two"
  tmux split-window -t "=$1:2" -c "$root/proj/lower"
}
pane_ready() { [[ $(tmux capture-pane -p -t "$1") == *'ready>'* ]]; }
conversation_open() { grep -qs "$1" "$HOME"/.claude/sessions/*.json; }
start_claude() { # <pane target> <id> [folder]
  local folder=${3:-$root/proj}
  : >"$HOME/.claude/projects/p/$2.jsonl"
  until_true 10 pane_ready "$1"
  tmux send-keys -t "$1" -l -- "cd -- ${folder@Q} && claude --resume $2"
  tmux send-keys -t "$1" Enter
  until_true 10 conversation_open "$2" || fail "setup: the stub claude $2 did not start"
}
no_server() { ! tmux -N list-sessions; }
crash() { # what a crash leaves: no server, no Claude, no registrations
  kill -9 "$(tmux display-message -p '#{pid}')"
  until_true 5 no_server
  sleep 0.3
  rm -f "${HOME:?}"/.claude/sessions/*.json
  : >"$HOME/claude.log"
}
before_tmux() { # <argument> <script>
  printf '%s\n' "$1" >"$HOME/on-tmux.word"
  printf '%s\n' "$2" >"$HOME/on-tmux"
}
kill_server_now="kill -9 \"\$('$real_tmux' -N display-message -p '#{pid}')\"; sleep 0.3"
kill_script_now() { echo "kill -9 \"\$(script-pid $1)\"; sleep 0.3"; }

layout() { tmux list-panes -a -F '#{session_name}|#{window_index}|#{window_name}|#{window_active}|#{pane_index}|#{pane_active}|#{pane_width}x#{pane_height}+#{pane_left}+#{pane_top}|#{pane_current_path}' | sort; }
panes_of() { tmux list-panes -s -t "=$1:" -F '#{window_index}|#{window_name}|#{window_active}|#{pane_index}|#{pane_active}|#{pane_id}|#{pane_pid}|#{window_layout}' | sort; }
sessions() { tmux list-sessions -F '#{session_name}' 2>/dev/null | sort | paste -sd, -; }
saves() { find "$state/servers" -name '*.save' | wc -l; }
settled() { find "$state/settled" -name '*.save' | wc -l; }
save() { "$script" save || fail "save failed"; }
restore() { "$script" restore "$@" 2>"$root/err" || fail "restore failed: $(cat "$root/err")"; }

attach_terminal() { # <session>
  script -qfc "tmux attach -t '=$1'" /dev/null < <(exec sleep 60) >/dev/null 2>&1 &
  terminals+=($!)
  until_true 5 clients_are "$1" || fail "setup: no terminal on $1"
}
# Opens a layout in a terminal of its own, whose keyboard is the fifo <name>.keys.
open_terminal() { # <name> <layout>
  mkfifo "$root/$1.keys"
  sleep 600 >"$root/$1.keys" &
  terminals+=($!)
  script -qfc "exec '$script' open '$2'" "$root/$1.out" <"$root/$1.keys" >/dev/null 2>&1 &
  terminals+=($!)
  opened=$!
}
press() { printf '%s' "$2" >"$root/$1.keys"; }
shows() { grep -q -- "$2" "$root/$1.out"; }
prompts() { cat "$@" | grep -c 'Restoring in 5'; }
clients() { tmux list-clients -F '#{client_session}' 2>/dev/null | sort | paste -sd, -; }
clients_are() { [[ $(clients) == "$1" ]]; }

id_a=aaaaaaaa-0000-4000-8000-000000000001
id_b=bbbbbbbb-0000-4000-8000-000000000002

case_round_trip() {
  make_session uphill
  make_session uphill-site
  make_session 'my work'
  tmux new-session -d -s background -n job
  tmux new-session -d -s demo-files -n stage
  tmux split-window -t '=uphill:1' -l 5 -c "$root/proj/lower"
  tmux split-window -h -t '=uphill:1' -c "$root/proj/two"
  tmux select-window -t '=uphill:1'
  local odd="$root/it's \$(touch pwned) a;b  \"q\" \`x\`"$'\ttab' before
  mkdir "$odd"
  start_claude '=uphill:2.2' $id_a
  start_claude '=my work:1.1' $id_b "$odd"
  # An untitled pane shifts the fields of resurrect's line.
  tmux select-pane -t '=uphill-site:1.1' -T ''
  before=$(layout | grep -vE '^(background|demo-)')
  save
  same "saves on file" "$(saves)" 1
  grep -q "^pane${tab}background" "$state"/servers/*.save && fail "the background session was saved"
  grep -q "^pane${tab}demo-" "$state"/servers/*.save && fail "a demo session was saved"
  crash
  restore
  until_true 10 conversation_open $id_a || fail "conversation a was not reopened"
  until_true 10 conversation_open $id_b || fail "conversation b was not reopened: $(tmux capture-pane -p -t '=my work:1.1')"
  same "layout" "$(layout)" "$before"
  same "claude runs" "$(sort "$HOME/claude.log")" "$(printf '%s\n' "$root/proj|--resume $id_a" "$odd|--resume $id_b" | sort)"
  find "$root" -name pwned | grep -q . && fail "a folder name was run as a command"
  same "leftover marks" "$(tmux list-panes -a -F '#{@claude_to_resume}' | grep -c .)" 0
  same "never-overwrite option" "$(tmux show-options -gqv @resurrect-never-overwrite)" ''
  same "settled" "$(settled)" 1
  crash
  restore
  until_true 10 conversation_open $id_b || fail "conversation b was not reopened after a second crash"
  same "layout after a second crash" "$(layout)" "$before"
}

# Restores beside one running session with a terminal on it; the save holds uphill, uphill-site and alpha.
restore_beside() { # <running session>
  local running=$1 before
  make_session uphill
  make_session uphill-site
  make_session alpha
  save
  crash
  if [[ $running == 0 ]]; then
    tmux new-session -d -s 0 -n main -c "$root/proj"
  else
    make_session "$running"
    tmux select-pane -t "=$running:2.1"
  fi
  attach_terminal "$running"
  before=$(panes_of "$running")
  restore
  same "panes of $running" "$(panes_of "$running")" "$before"
  same "terminal on $running" "$(clients)" "$running"
  same "sessions" "$(sessions)" "$(printf '%s\n' alpha uphill uphill-site "$running" | sort -u | paste -sd, -)"
  for name in alpha uphill uphill-site; do same "panes of $name" "$(panes_of $name | wc -l)" 3; done
}
case_beside_longer_name() { restore_beside uphill-site; }
case_beside_shorter_name() { restore_beside uphill; }
case_beside_session_0() { restore_beside 0; }

case_server_dies_mid_save() {
  make_session alpha
  save
  local good
  good=$(cat "$state"/servers/*.save)
  before_tmux show-window-options "$kill_server_now"
  "$script" save || fail "a server that ended during the save is not an error"
  [[ -e $HOME/on-tmux.ran ]] || fail "setup: the server was not killed"
  same "good save" "$(cat "$state"/servers/*.save)" "$good"
  "$script" save || fail "no server is not an error"
  no_server || fail "a save started a server"
}

case_rejects_bad_saves() {
  make_session alpha
  save
  crash
  sleep 1
  make_session beta
  # A plugin that writes nothing while the server runs.
  local broken=$root/broken
  mkdir -p "$broken/scripts"
  printf '#!/bin/bash\nexit 0\n' >"$broken/scripts/save.sh"
  chmod +x "$broken/scripts/save.sh"
  ln -sfn "$broken" "$HOME/.tmux/plugins/tmux-resurrect"
  "$script" save 2>/dev/null && fail "a save that wrote nothing succeeded"
  same "saves" "$(saves)" 1
  ln -sfn "$plugin" "$HOME/.tmux/plugins/tmux-resurrect"
  # The new server's save sits beside the one on offer, and an empty file is passed over.
  save
  same "saves of both servers" "$(saves)" 2
  : >"$state/servers/1-1.save"
  restore
  same "sessions" "$(sessions)" alpha,beta
}

# The server ends after its layout was read and before its conversations are.
case_server_dies_before_the_claude_map() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  local good
  good=$(cat "$state"/servers/*.save)
  before_tmux "#{pane_id}$tab#{pane_pid}$tab#{session_name}$tab#{window_index}$tab#{pane_index}" "$kill_server_now"
  "$script" save || fail "a server that ended during the save is not an error"
  no_server || fail "setup: the server was not killed"
  same "good save" "$(cat "$state"/servers/*.save)" "$good"
}

case_save_fails_loudly() {
  make_session alpha
  mkdir -p "$(dirname "$state")"
  : >"$state"
  "$script" save 2>/dev/null && fail "a save with no usable folder succeeded"
  rm "${state:?}"
  mkdir "$root/bin"
  printf '#!/bin/sh\nexit 127\n' >"$root/bin/jq"
  chmod +x "$root/bin/jq"
  PATH=$root/bin:$PATH "$script" save 2>/dev/null && fail "a save without jq succeeded"
}

case_many_panes() {
  tmux new-session -d -s grid -n tiles -x 200 -y 60 -c "$root/proj"
  local before _
  for _ in {2..20}; do
    tmux split-window -t '=grid:1' -c "$root/proj/two" || fail "setup: no room for a pane"
    tmux select-layout -t '=grid:1' tiled
  done
  before=$(tmux list-panes -a -F '#{session_name}|#{window_index}|#{pane_index}|#{pane_current_path}')
  save
  crash
  restore
  same "panes" "$(tmux list-panes -a -F '#{session_name}|#{window_index}|#{pane_index}|#{pane_current_path}')" "$before"
}

case_missing_pane_keeps_the_offer() {
  make_session alpha
  save
  crash
  local broken=$root/broken
  cp -R "$plugin" "$broken"
  sed -i 's/^new_pane() {/&\nreturn 0/' "$broken/scripts/restore.sh"
  ln -sfn "$broken" "$HOME/.tmux/plugins/tmux-resurrect"
  "$script" restore 2>/dev/null && fail "a restore without one of the panes succeeded"
  same "settled" "$(settled)" 0
  ln -sfn "$plugin" "$HOME/.tmux/plugins/tmux-resurrect"
  restore
  same "panes" "$(panes_of alpha | wc -l)" 3
}

case_crash_after_restore_beside_own_save() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  sleep 1
  make_session beta
  save
  restore
  same "settled" "$(settled)" 1
  crash
  restore
  same "sessions" "$(sessions)" alpha,beta
  until_true 10 conversation_open $id_a || fail "the conversation was lost"
}

case_failed_final_save_keeps_the_offer() {
  make_session alpha
  save
  crash
  local broken=$root/broken
  cp -R "$plugin" "$broken"
  printf '#!/bin/bash\nexit 0\n' >"$broken/scripts/save.sh"
  ln -sfn "$broken" "$HOME/.tmux/plugins/tmux-resurrect"
  "$script" restore 2>"$root/err" && fail "a restore whose final save failed succeeded"
  same "sessions" "$(sessions)" alpha
  same "settled" "$(settled)" 0
  grep -q 'stays on offer' "$root/err" || fail "not told that the save stays on offer: $(cat "$root/err")"
  ln -sfn "$plugin" "$HOME/.tmux/plugins/tmux-resurrect"
  open_terminal one alpha
  until_true 10 clients_are alpha || fail "did not attach"
  same "settled by the next opener" "$(settled)" 1
}

case_second_server_dies_unsettled() {
  make_session alpha
  save
  crash
  sleep 1
  make_session beta
  save
  crash
  restore
  same "sessions" "$(sessions)" alpha
  same "settled saves" "$(settled)" 2
}

case_write_cut_off_mid_save() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  local good layout_bytes long_name registration
  good=$(cat "$state"/servers/*.save)
  layout_bytes=$(grep -vE '^(saved_at|claude)' "$state"/servers/*.save | wc -c)
  # The conversation's line crosses a file size limit that the layout fits in.
  registration=$(echo "$HOME"/.claude/sessions/*.json)
  long_name=$(printf 'x%.0s' {1..1500})
  jq --arg name "$long_name" '.name = $name' "$registration" >"$root/registration"
  cp "$root/registration" "$registration"
  (
    trap '' XFSZ
    ulimit -f $(((layout_bytes + 1023) / 1024))
    "$script" save 2>/dev/null
  ) && fail "a save that was cut off succeeded"
  same "good save" "$(cat "$state"/servers/*.save)" "$good"
  find "$state" -name '*new.save' | grep -q . && fail "the partial file was left"
  save
  grep -q "$long_name" "$state"/servers/*.save || fail "setup: the longer save does not hold the name"
}

case_script_killed_mid_save() {
  make_session alpha
  save
  local good
  good=$(cat "$state"/servers/*.save)
  before_tmux show-window-options "$(kill_script_now save)"
  "$script" save 2>/dev/null && fail "setup: the save was not killed"
  same "good save" "$(cat "$state"/servers/*.save)" "$good"
  until_true 10 flock -n "$state/lock" true || fail "the lock of a dead save was not released"
  save
  find "$state" -maxdepth 1 -name 'work.*' | grep -q . && fail "a work folder was left"
}

# Starts a restore and holds it at the end of resurrect's part, before any session has its real name.
start_held_restore() { # <command...>
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  echo "set -g @resurrect-hook-post-restore-all 'touch $root/held; while [ -e $root/hold ]; do sleep 0.1; done'" >>"$HOME/.tmux.conf"
  touch "$root/hold"
  "$@"
  until_true 20 test -e "$root/held" || fail "setup: the restore did not reach the hold"
}
# What the next opener owes after a restore that was killed under temporary names.
next_opener_finishes() {
  until_true 10 flock -n "$state/lock" true || fail "the lock was not released"
  same "sessions after the kill" "$(sessions)" __restoring_0001,__restoring_placeholder
  "$script" save 2>/dev/null && fail "half-restored sessions were saved"
  same "saves" "$(saves)" 1
  same "settled after the kill" "$(settled)" 0
  open_terminal next alpha
  until_true 5 shows next 'Restore 1 session saved' || fail "the save is no longer on offer"
  until_true 25 clients_are alpha || fail "the next opener did not attach: $(clients)"
  same "sessions" "$(sessions)" alpha
  same "panes" "$(panes_of alpha | wc -l)" 3
  until_true 10 conversation_open $id_a || fail "the conversation was not reopened"
  same "claude runs" "$(wc -l <"$HOME/claude.log")" 1
  same "settled" "$(settled)" 1
  save
}
restore_in_background() { "$script" restore 2>/dev/null & }
save_is_skipped() {
  "$script" save 2>"$root/err" || fail "a save during a restore is not an error"
  grep -q skipped "$root/err" || fail "$1: $(cat "$root/err")"
}

case_killed_before_rename() {
  start_held_restore restore_in_background
  save_is_skipped "the timer's save ran during a restore"
  kill -9 $!
  # resurrect's half goes on alone and holds the lock.
  save_is_skipped "the save ran while an orphaned restore went on"
  rm "${root:?}/hold"
  next_opener_finishes
}

case_terminal_killed_before_rename() {
  start_held_restore open_terminal one alpha
  kill -9 "$(script-pid open alpha)"
  # The hang-up ends resurrect's half too, or it ends here.
  rm "${root:?}/hold"
  next_opener_finishes
}

case_killed_before_resume() {
  make_session alpha
  make_session beta
  start_claude '=alpha:1.1' $id_a
  save
  crash
  # The kill comes just before the call that renames, which still goes through.
  before_tmux rename-session "$(kill_script_now restore)"
  "$script" restore 2>/dev/null
  until_true 5 tmux has-session -t =alpha || fail "setup: alpha was not renamed: $(sessions)"
  grep -q . "$HOME/claude.log" && fail "setup: the conversation was already reopened"
  restore
  same "sessions" "$(sessions)" alpha,beta
  until_true 10 conversation_open $id_a || fail "the conversation of the renamed session was not reopened"
  same "claude runs" "$(wc -l <"$HOME/claude.log")" 1
}

case_killed_after_the_last_rename() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  before_tmux kill-session "$(kill_script_now restore)"
  "$script" restore 2>/dev/null
  same "settled after the kill" "$(settled)" 0
  open_terminal one alpha
  until_true 20 clients_are alpha || fail "did not attach: $(clients)"
  same "settled" "$(settled)" 1
  crash
  restore
  same "sessions after a second crash" "$(sessions)" alpha
  until_true 10 conversation_open $id_a || fail "the conversation was lost"
}

case_killed_before_typing_a_resume() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  # Also ends the call that would have typed.
  before_tmux send-keys "tmux list-panes -a -F '#{@claude_to_resume}' >'$root/marks'; $(kill_script_now restore); kill -9 \$PPID"
  "$script" restore 2>/dev/null
  [[ -e $root/marks ]] || fail "setup: nothing was typed"
  grep -q . "$root/marks" && fail "the pane was still marked when the command was typed"
  open_terminal one alpha
  until_true 20 clients_are alpha || fail "did not attach: $(clients)"
  same "settled" "$(settled)" 1
  grep -q "^claude.*$id_a" "$state"/servers/*.save || fail "the unopened conversation is not in the save that ends the restore"
}

case_server_dies_mid_restore() {
  make_session alpha
  save
  crash
  before_tmux split-window "$kill_server_now"
  "$script" restore 2>/dev/null && fail "a restore whose server died succeeded"
  same "settled" "$(settled)" 0
  no_server || fail "resurrect started a server of its own: $(sessions)"
  restore
  same "sessions" "$(sessions)" alpha
  same "panes" "$(panes_of alpha | wc -l)" 3
}

case_name_taken_before_rename() {
  make_session alpha
  make_session beta
  start_claude '=alpha:1.1' $id_a
  save
  crash
  before_tmux rename-session "'$real_tmux' -N new-session -d -s alpha -n theirs"
  restore
  grep -q "'alpha' was created meanwhile" "$root/err" || fail "the clash was not reported"
  same "sessions" "$(sessions)" alpha,beta
  same "the other program's session" "$(tmux list-windows -t =alpha: -F '#{window_name}')" theirs
  grep -q . "$HOME/claude.log" && fail "a conversation was opened in the other program's session"
  same "settled" "$(settled)" 1
}

case_two_openers_without_server() {
  make_session alpha
  save
  crash
  open_terminal one alpha
  open_terminal two other
  until_true 40 clients_are alpha,other || fail "terminals: $(clients)"
  same "prompts" "$(prompts "$root"/{one,two}.out)" 1
  same "sessions" "$(sessions)" alpha,other
  same "layouts loaded" "$(cat "$HOME/tmuxifier.log")" 'load-session other'
  # The window title the desktop looks for, which the layout sets and a restore loses.
  same "title" "$(tmux show-options -qv -t =alpha: set-titles-string)" 'Tmux alpha #{pane_current_command}'
}

case_two_openers_beside_server() {
  make_session alpha
  save
  crash
  tmux new-session -d -s mine
  open_terminal one alpha
  open_terminal two mine
  until_true 40 clients_are alpha,mine || fail "terminals: $(clients)"
  same "prompts" "$(prompts "$root"/{one,two}.out)" 1
  same "sessions" "$(sessions)" alpha,mine
}

case_decline() {
  make_session alpha
  save
  crash
  open_terminal one other
  until_true 5 shows one 'any key starts fresh' || fail "no prompt"
  press one x
  until_true 10 clients_are other || fail "did not start fresh: $(clients)"
  same "sessions" "$(sessions)" other
  same "settled" "$(settled)" 1
  open_terminal two other
  until_true 10 clients_are other,other || fail "the second opener did not attach"
  shows two 'Restore ' && fail "a declined save was offered again"
  restore "$(echo "$state"/settled/*.save)"
  same "sessions after a manual restore" "$(sessions)" alpha,other
}

case_decline_with_an_arrow_key() {
  make_session alpha
  save
  crash
  open_terminal one other
  until_true 5 shows one 'any key starts fresh' || fail "no prompt"
  press one $'\e[A'
  until_true 10 clients_are other || fail "did not start fresh: $(clients)"
  until_true 10 pane_ready =other:
  sleep 1
  [[ $(tmux capture-pane -p -t =other:) == *'[A'* ]] && fail "the rest of the key was typed into the shell"
}

case_prompt_terminal_closed() {
  make_session alpha
  save
  crash
  open_terminal one alpha
  until_true 5 shows one 'any key starts fresh' || fail "no prompt"
  kill -9 "$opened"
  until_true 5 flock -n "$state/lock" true || fail "a closed prompt kept the lock"
  no_server || fail "a closed prompt started a server"
  same "settled" "$(settled)" 0
  open_terminal two alpha
  until_true 20 clients_are alpha || fail "the next opener did not restore"
  shows two 'Restore 1 session' || fail "the save was not offered again"
}

case_conversations_that_stay_closed() {
  make_session alpha
  make_session beta
  start_claude '=alpha:1.1' $id_a
  : >"$HOME/.claude/projects/p/$id_b.jsonl"
  save
  local file record
  file=$(echo "$state"/servers/*.save)
  record=$(grep "^claude.*$id_a" "$file" | cut -f5)
  {
    grep -v '^claude' "$file"
    printf 'claude\talpha\t1\t1\t%s\n' "$record"
    printf 'claude\tbeta\t1\t1\t%s\n' "$record"
    printf 'claude\tbeta\t2\t1\t{"id":"%s"}\n' $id_b
    printf 'claude\tbeta\t2\t2\t{"id":"cccccccc-0000-4000-8000-000000000003","cwd":"/","name":"lost"}\n'
    printf 'claude\talpha\t2\t2\t{"id":"$(touch %s/pwned)","cwd":"/","name":"bad"}\n' "$root"
  } >"$root/edited"
  mv "$root/edited" "$file"
  crash
  restore
  until_true 10 conversation_open $id_a || fail "the doubled conversation was not reopened once"
  pane_says '=beta:1.1' 'open in another pane'
  pane_says '=beta:2.1' 'its folder is gone: unknown'
  pane_says '=beta:2.2' 'transcript is gone'
  pane_says '=alpha:2.2' 'id is not valid'
  same "claude runs" "$(cat "$HOME/claude.log")" "$root/proj|--resume $id_a"
  [[ -e $root/pwned ]] && fail "an id was run as a command"
}
pane_shows() { [[ $(tmux capture-pane -pJ -t "$1") == *"$2"* ]]; }
pane_says() { until_true 10 pane_shows "$1" "$2" || fail "pane $1 does not say '$2'"; }

case_conversation_already_open() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  tmux new-session -d -s keep -c "$root/proj"
  start_claude '=keep:1.1' $id_a
  restore
  pane_says '=alpha:1.1' 'already open'
  same "claude runs" "$(wc -l <"$HOME/claude.log")" 1
}

case_busy_and_slow_panes() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  start_claude '=alpha:2.1' $id_b
  save
  crash
  # Every shell needs two seconds, and the ones in window 1 then run something of their own.
  printf 'sleep 2\n[[ $(tmux display-message -p -t $TMUX_PANE "#{window_index}") == 1 ]] && sleep 60\n' >>"$HOME/.zshrc"
  restore
  grep -q 'busy.*chat aaaa' "$root/err" || fail "the busy pane was not reported: $(cat "$root/err")"
  until_true 10 conversation_open $id_b || fail "the slow pane's conversation was not reopened"
  same "claude runs" "$(cat "$HOME/claude.log")" "$root/proj|--resume $id_b"
  save
  grep -q "^claude.*$id_a" "$state"/servers/*.save || fail "the busy pane's conversation was dropped from the next save"
}

# Restores a session whose shells are all busy, one of them where a conversation belongs.
restore_with_busy_panes() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  cp "$HOME/.zshrc" "$root/zshrc"
  printf 'sleep 60\n' >>"$HOME/.zshrc"
  TMUX_RESTORE_READY_SECS=2 restore
  mv "$root/zshrc" "$HOME/.zshrc"
}

case_conversation_moved_from_a_busy_pane() {
  restore_with_busy_panes
  grep -q "^claude${tab}alpha.*$id_a" "$state"/servers/*.save || fail "setup: the busy pane lost its conversation"
  tmux new-session -d -s keep -c "$root/proj"
  start_claude '=keep:1.1' $id_a
  save
  same "panes with the conversation" "$(grep '^claude' "$state"/servers/*.save | cut -f2)" keep
}

case_closed_conversation_stays_closed() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  # Slow enough that the save at the end of the restore does not see it.
  echo 3 >"$HOME/claude-start-secs"
  restore
  until_true 10 conversation_open $id_a || fail "setup: the conversation was not reopened"
  # Closed before any timed save saw it running, with something else in the pane by then.
  tmux send-keys -t '=alpha:1.1' C-d
  until_true 5 pane_runs '=alpha:1.1' zsh || fail "setup: the conversation did not close"
  tmux send-keys -t '=alpha:1.1' 'sleep 300' Enter
  until_true 5 pane_runs '=alpha:1.1' sleep || fail "setup: the pane is not busy"
  save
  grep -q '^claude' "$state"/servers/*.save && fail "a closed conversation is still saved"
}

case_new_windows_have_the_normal_size() {
  make_session alpha
  save
  crash
  restore
  tmux new-window -d -t =alpha:
  same "size" "$(tmux display-message -p -t =alpha:3 '#{window_width}x#{window_height}')" 80x24
}

case_locale_without_utf8() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  LC_ALL=C save
  grep -q "^claude${tab}alpha${tab}1${tab}1${tab}.*$id_a" "$state"/servers/*.save || fail "the conversation is not in the save"
  crash
  LC_ALL=C restore
  same "panes" "$(panes_of alpha | wc -l)" 3
  until_true 10 conversation_open $id_a || fail "the conversation was not reopened"
}

case_named_save_ends_with_a_save() {
  make_session alpha
  save
  cp "$state"/servers/*.save "$root/named.save"
  crash
  "$script" restore >/dev/null 2>&1
  tmux new-session -d -s keep
  tmux kill-session -t =alpha
  save
  restore "$root/named.save"
  grep -q "^pane${tab}alpha" "$state"/servers/*.save || fail "the restored session is not in this server's save"
}

case_busy_pane_is_reported_after_attach() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  printf 'sleep 60\n' >>"$HOME/.zshrc"
  open_terminal one alpha
  until_true 30 clients_are alpha || fail "did not attach: $(clients)"
  until_true 5 tmux_said "$id_a" || fail "tmux does not name the conversation"
}
tmux_said() { tmux show-messages | grep -q "message: .*$1"; }

case_save_right_after_resume() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  echo 30 >"$HOME/claude-start-secs"
  restore
  grep -q "^claude.*$id_a" "$state"/servers/*.save || fail "a conversation not started yet is missing from the save that ends a restore"
  until_true 5 grep -q . "$HOME/claude.log" || fail "setup: claude was not started"
  save
  grep -q "^claude${tab}alpha${tab}1${tab}1${tab}.*$id_a" "$state"/servers/*.save || fail "a conversation still starting was dropped from the save"
}

pane_runs() { [[ $(tmux display-message -p -t "$1" '#{pane_current_command}') == "$2" ]]; }
case_programs_and_groups() {
  make_session alpha
  tmux new-session -d -s alpha-view -t =alpha
  until_true 10 pane_ready '=alpha:1.1'
  tmux send-keys -t '=alpha:1.1' 'tail -f /dev/null' Enter
  until_true 5 pane_runs '=alpha:1.1' tail || fail "setup: tail did not start"
  save
  crash
  restore
  same "sessions" "$(sessions)" alpha,alpha-view
  same "group" "$(tmux display-message -p -t =alpha-view: '#{session_group_list}')" alpha,alpha-view
  until_true 5 pane_runs '=alpha:1.1' tail || fail "tail was not restarted"
}

case_colon_in_a_name() {
  tmux new-session -d -s 'a:b' -n one -c "$root/proj" || return 0
  # Without the window name: resurrect cannot read automatic-rename through a session name with a colon, so tmux renames
  # the restored window after its program, sooner or later.
  local before
  before=$(layout | cut -d'|' -f1,2,4-)
  save
  crash
  restore
  same "layout" "$(layout | cut -d'|' -f1,2,4-)" "$before"
}

case_layout_session_name() {
  printf 'session_name="Config"\n' >"$HOME/.tmuxifier/layouts/config.session.sh"
  make_session Config
  save
  crash
  open_terminal one config
  until_true 20 clients_are Config || fail "did not attach to the layout's session: $(clients)"
  [[ -e $HOME/tmuxifier.log ]] && fail "the layout was loaded although its session came back"
}

# A failed process list must not pass for a server without conversations.
case_save_without_ps() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  local good
  good=$(cat "$state"/servers/*.save)
  mkdir "$root/bin"
  printf '#!/bin/sh\nexit 1\n' >"$root/bin/ps"
  chmod +x "$root/bin/ps"
  PATH=$root/bin:$PATH "$script" save 2>/dev/null && fail "a save without ps succeeded"
  same "good save" "$(cat "$state"/servers/*.save)" "$good"
}

# Without a process list a busy pane looks idle, and the resume command would be typed into what it runs.
case_resume_without_ps() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  printf 'sleep 60\n' >>"$HOME/.zshrc"
  mkdir "$root/bin"
  # Only the list the resume reads fails, so the save that ends the restore still works.
  printf '#!/bin/sh\n[ "$*" = "-eo ppid=" ] && exit 1\nexec %q "$@"\n' "$(command -v ps)" >"$root/bin/ps"
  chmod +x "$root/bin/ps"
  PATH=$root/bin:$PATH TMUX_RESTORE_READY_SECS=7 restore
  pane_shows '=alpha:1.1' 'claude --resume' && fail "a command was typed into a busy pane"
  grep -q 'busy.*chat aaaa' "$root/err" || fail "the conversation was not reported: $(cat "$root/err")"
  grep -q "^claude${tab}alpha.*$id_a" "$state"/servers/*.save || fail "the conversation is not in the save"
}

case_opener_without_jq() {
  make_session alpha
  start_claude '=alpha:1.1' $id_a
  save
  crash
  mkdir "$root/bin"
  printf '#!/bin/sh\nexit 127\n' >"$root/bin/jq"
  chmod +x "$root/bin/jq"
  PATH=$root/bin:$PATH "$script" restore 2>"$root/err" && fail "a restore without jq succeeded"
  grep -q 'jq is missing' "$root/err" || fail "restore does not say why: $(cat "$root/err")"
  PATH=$root/bin:$PATH open_terminal one other
  # A terminal that gets the question answers it by waiting.
  until_true 20 clients_are other || fail "the opener did not open its session: $(clients)"
  shows one 'jq is missing' || fail "the opener does not say why"
  same "sessions" "$(sessions)" other
  same "saves on offer" "$(saves)" 1
  same "settled" "$(settled)" 0
}

case_plugin_missing() {
  ln -sfn "$root/nowhere" "$HOME/.tmux/plugins/tmux-resurrect"
  "$script" save 2>/dev/null && fail "a save without the plugin succeeded"
  open_terminal one other
  until_true 10 clients_are other || fail "the opener did not open its layout"
}

if (($#)); then cases=("$@"); else mapfile -t cases < <(declare -F | sed -n 's/^declare -f case_//p'); fi
for name in "${cases[@]}"; do
  if ! declare -F "case_$name" >/dev/null; then
    echo "no such case: $name" >&2
    exit 2
  fi
  start_case "$name"
  "case_$name"
done

if ((failures)); then
  echo "tmux-restore: $failures failed" >&2
  exit 1
fi
echo "tmux-restore: ok"
