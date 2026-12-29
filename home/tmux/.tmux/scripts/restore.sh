#!/usr/bin/env bash
# Brings the tmux sessions, and the Claude conversation in each pane, back after a crash or reboot. tmux-resurrect
# writes and rebuilds the layout; this script decides which save is good, when it is offered and what happens to it.
#
#   restore.sh save              save the running server; tmux-save.timer calls it every 5 minutes
#   restore.sh open <layout>     what every opener runs: offer the previous sessions, then attach to the layout's session,
#                                or load the layout when that session does not exist
#   restore.sh restore [<save>]  restore the save on offer without asking, or a named save file
#
# A save belongs to one server (`servers/<start time>-<pid>.save`), so a new server never overwrites the save of the one
# that crashed. The oldest save of a server that is gone is the one on offer. Restoring or declining it moves it to
# `settled/`, where it stays for `restore <save>`.

set -uo pipefail

# Everything here works on the default server. An opener run inside tmux needs its own server only for the last step.
caller_tmux=${TMUX-}
unset TMUX TMUX_PANE

plugin=$HOME/.tmux/plugins/tmux-resurrect
state_dir=${XDG_DATA_HOME:-$HOME/.local/share}/tmux/restore
claude_dir=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
layout_dir=${TMUXIFIER_LAYOUT_PATH:-$HOME/.tmuxifier/layouts}
# Left out of saves. The jobs of scripts/background.sh would come back as idle shells that its list shows as running, and
# the Demo profile refuses a demo session that came back without its marker.
unsaved_sessions='^(background|demo-.*)$'
# Sessions carry a name with this prefix while a restore is unfinished, so a leftover one is recognised.
unfinished=__restoring_
placeholder=${unfinished}placeholder
prompt_secs=5
shell_ready_secs=${TMUX_RESTORE_READY_SECS:-20}
lock_wait_secs=120
busy_notice=
tab=$'\t'

say() { printf '%s\n' "$*" >&2; }
die() {
  say "tmux restore: $*"
  exit 1
}

# -N: never start a server. One started from here by accident would hide that the old one is gone, and one started by
# the save would die with the service. -u: in a locale without UTF-8, tmux prints a tab as `_`. fd 9 is the lock, which a long-lived process must not inherit.
live_tmux() { command tmux -u -N "$@" 9>&-; }

have_jq() { jq -n 1 &>/dev/null; }

server_id() { live_tmux display-message -p '#{start_time}-#{pid}' 2>/dev/null; }

wait_for_server_exit() {
  local _
  for _ in {1..50}; do
    server_id >/dev/null || return 0
    sleep 0.1
  done
}

has_session() { live_tmux has-session -t "=$1" 2>/dev/null; }

# One lock covers saving, asking and restoring. resurrect's restore inherits it, so it stays taken when this script is
# killed while the restore goes on. Fails with 2 when another run holds it, and with 1 when it cannot be used at all.
take_lock() {
  mkdir -p "$state_dir/servers" "$state_dir/settled" && chmod 700 "$state_dir" || return 1
  exec 9>"$state_dir/lock" || return 1
  flock "$@" 9
  case $? in
  0) ;;
  1) return 2 ;;
  *) return 1 ;;
  esac
  # Left behind by a killed run; only the lock's holder has a work folder.
  rm -rf "${state_dir:?}"/work.*
  work=$(mktemp -d "$state_dir/work.XXXXXX")
}

release_lock() {
  [[ -n ${work-} ]] && rm -rf "${work:?}"
  exec 9>&-
}

## Saves

# Drops the unsaved sessions, the lines ps adds when it matches a second process, and the damage of an empty pane
# title: resurrect reads its own tab-separated lines with `read`, which swallows the empty field and shifts the rest.
clean_layout() {
  awk -v unsaved="$unsaved_sessions" -v host="${HOSTNAME%%.*}" '
    BEGIN { FS = OFS = "\t" }
    $1 !~ /^(grouped_session|pane|window|state)$/ { next }
    $1 != "state" && $2 ~ unsaved { next }
    $1 == "grouped_session" && $3 ~ unsaved { next }
    $1 == "pane" && $7 ~ /^:/ && $8 ~ /^[01]$/ { $11 = ":"; $10 = $9; $9 = $8; $8 = $7; $7 = host }
    { print }
  ' "$1"
}

has_panes() { awk -F'\t' '$1 == "pane" { found = 1; exit } END { exit !found }' "$1"; }

# resurrect writes the state line last, so a server that died during the save leaves a file without one.
layout_is_complete() {
  awk -v unfinished="$unfinished" '
    BEGIN { FS = "\t" }
    $1 == "pane" { if (NF != 11 || $3 $6 !~ /^[0-9]+$/ || $8 !~ /^:/) bad = 1; panes[$2 FS $3] = 1; count++ }
    $1 == "window" { if (NF != 8) bad = 1; windows[$2 FS $3] = 1 }
    $1 == "state" { state = 1; next }
    index($2, unfinished) == 1 { bad = 1 }
    END {
      for (w in panes) if (!(w in windows)) bad = 1
      for (w in windows) if (!(w in panes)) bad = 1
      exit !(count && state && !bad)
    }
  ' "$1"
}

# Runs one of resurrect's scripts against a folder of ours. Its scripts are bash and call `tmux` by name, so an exported
# function can answer their option lookups: no server option changes, and a crash leaves none changed.
run_resurrect() (
  script=$1 resurrect_dir=$2
  # shellcheck disable=SC2329  # resurrect's scripts call it
  tmux() {
    # resurrect stacks a window's panes before it applies the saved layout, and a detached window has 24 rows, room for
    # 12 panes. The layout then sets the saved size.
    [[ ${3-} == new-session ]] && set -- "${@:1:3}" -y 400 "${@:4}"
    case "$1 ${*: -1}" in
    "show-option @resurrect-dir") echo "$resurrect_dir" ;;
    # Without it resurrect kills a session named 0 when the server has a single pane.
    "show-option @resurrect-never-overwrite") echo on ;;
    # resurrect picks windows by moving the attached terminal, and then a pane by its bare index. Selecting them in
    # their own session leaves every terminal where it is, and works with none attached.
    "switch-client "*)
      restored_window=$3
      command tmux -u -N select-window -t "=$3" 9>&-
      ;;
    "select-pane "*)
      if [[ $# -eq 3 && $3 =~ ^[0-9]+$ ]]; then
        command tmux -u -N select-pane -t "=$restored_window.$3" 9>&-
      else
        command tmux -u -N "$@" 9>&-
      fi
      ;;
    *) command tmux -u -N "$@" 9>&- ;;
    esac
  }
  export -f tmux
  export resurrect_dir
  # resurrect reads the socket from $TMUX.
  TMUX=$(command tmux -u -N display-message -p '#{socket_path},#{pid},0') || exit 1
  export TMUX
  "$plugin/scripts/$script" quiet >/dev/null 2>&1
)

# Prints "<pid> <conversation id> <json>" for each interactive Claude that is running.
running_claudes() {
  local file pid started stat fields record
  for file in "$claude_dir"/sessions/*.json; do
    IFS=$tab read -r pid started record < <(jq -r '
      select(.kind == "interactive" and (.sessionId | type) == "string")
      | [(.pid | tostring), (.procStart // "-" | tostring), .sessionId + "\t" + ({id: .sessionId, cwd, name} | tojson)]
      | join("\t")' "$file" 2>/dev/null) || continue
    stat=$(cat "/proc/$pid/stat" 2>/dev/null) || continue
    # The command name in field 2 can hold spaces, so count from its closing parenthesis. A reused pid differs in start.
    read -ra fields <<<"${stat##*) }"
    [[ $started == - || $started == "${fields[19]}" ]] || continue
    printf '%s\t%s\n' "$pid" "$record"
  done
}

# Prints a "claude" line for each saved pane that has a conversation: session, window index, pane index, json.
# With "restoring", a restored pane keeps the conversation it is about to get. Fails when a line could not be written.
claude_map() {
  local layout=$1 phase=$2 pid parent id json pane_id pane_pid address ancestor depth processes panes
  local -A parent_of=() address_of=() pane_id_of=() nearest=() found=() busy=() saved=() running=()
  # Read into variables first: a failure inside <(...) goes unseen, and the save would lose every conversation.
  processes=$(ps -eo pid=,ppid=) &&
    panes=$(live_tmux list-panes -a -F "#{pane_id}$tab#{pane_pid}$tab#{session_name}$tab#{window_index}$tab#{pane_index}") ||
    return 1
  while read -r pid parent; do
    parent_of[$pid]=$parent
    busy[$parent]=1
  done <<<"$processes"
  # A pane of a grouped session is listed once per session, and only one of those addresses is in the save.
  while IFS= read -r address; do saved[$address]=1; done < <(awk -F'\t' '$1 == "pane" { print $2 FS $3 FS $6 }' "$layout")
  while IFS=$tab read -r pane_id pane_pid address; do
    [[ -n ${saved[$address]-} ]] || continue
    address_of[$pane_pid]=$address
    pane_id_of[$pane_pid]=$pane_id
  done <<<"$panes"

  while IFS=$tab read -r pid id json; do
    running[$id]=1
    ancestor=$pid depth=0
    while [[ -n $ancestor && -z ${address_of[$ancestor]-} ]]; do
      ancestor=${parent_of[$ancestor]-}
      depth=$((depth + 1))
    done
    [[ -n $ancestor ]] || continue
    # An agent can start another one in its own pane; the pane's conversation is the one nearest its shell.
    [[ -z ${nearest[$ancestor]-} || $depth -lt ${nearest[$ancestor]} ]] || continue
    nearest[$ancestor]=$depth
    found[$ancestor]=$json
  done < <(running_claudes)

  for pane_pid in "${!address_of[@]}"; do
    # A Claude that was just resumed may not have registered yet, for example while it asks how to resume a long chat, and
    # a pane that was busy still waits for its own, unless that one runs somewhere by now.
    json=$(live_tmux show-options -pqv -t "${pane_id_of[$pane_pid]}" @claude_expected)
    [[ -z $json ]] || id=$(jq -r .id <<<"$json")
    if [[ -n $json && (-n ${found[$pane_pid]-} || -n ${running[$id]-} || (-z ${busy[$pane_pid]-} && $phase != restoring)) ]]; then
      live_tmux set-option -pu -t "${pane_id_of[$pane_pid]}" @claude_expected
      json=
    fi
    json=${found[$pane_pid]-$json}
    [[ -z $json ]] || printf 'claude\t%s\t%s\n' "${address_of[$pane_pid]}" "$json" || return 1
  done
}

# Fails with 1 when no good save could be written and with 2 when there is nothing to save. Either way the last one stays.
save_server() {
  local id=$1 phase=${2-} attempt
  local layout=$work/layout new=$work/new.save
  for attempt in 1 2 3; do
    # A window opened or closed halfway leaves a mismatch that the next attempt does not have.
    ((attempt == 1)) || sleep 1
    rm -rf "$work/save" && mkdir "$work/save"
    run_resurrect save.sh "$work/save"
    [[ $(server_id) == "$id" ]] || return 2
    [[ -s $work/save/last ]] || continue
    clean_layout "$work/save/last" >"$layout" || return 1
    if grep -q '^state' "$layout" && ! has_panes "$layout"; then return 2; fi
    layout_is_complete "$layout" || continue
    # A full disk cuts a write short, and the part that fits can still pass for a save.
    if ! { printf 'saved_at\t%s\n' "$(date +%s)" && cat "$layout" && claude_map "$layout" "$phase"; } >"$new"; then
      rm -f "$new"
      # A server that ended meanwhile is nothing to save, not a failure.
      [[ $(server_id) == "$id" ]] || return 2
      return 1
    fi
    # Without its server the map is empty.
    [[ $(server_id) == "$id" ]] || return 2
    # Flushed first: a power cut after the rename would otherwise leave an empty file in place of the good one.
    sync "$new" && mv "$new" "$state_dir/servers/$id.save" && return 0
    return 1
  done
  return 1
}

cmd_save() {
  local id
  [[ -x $plugin/scripts/save.sh ]] || die "tmux-resurrect is not installed (prefix + I installs it)"
  id=$(server_id) || return 0
  # Without it every save would lose the conversations and still look good.
  have_jq || die "jq is missing or broken, so nothing is saved"
  take_lock -n
  case $? in
  0) ;;
  2)
    say "tmux restore: a restore or another save is running, so this save is skipped"
    return 0
    ;;
  *) die "cannot write to $state_dir, so nothing is saved" ;;
  esac
  if [[ -n $(unfinished_sessions) ]]; then
    release_lock
    die "an earlier restore did not finish, so nothing is saved until a session opener or 'restore.sh restore' clears it"
  fi
  save_server "$id"
  local status=$?
  release_lock
  ((status != 1)) || die "no complete save could be written; the last good one stays"
}

## The save on offer

pending_save() {
  local file id
  id=$(server_id)
  # Names start with the server's start time, so the glob lists the oldest server first.
  for file in "$state_dir"/servers/*.save; do
    [[ -e $file && $(basename "$file" .save) != "$id" ]] || continue
    if layout_is_complete "$file"; then
      echo "$file"
      return
    fi
    mv "$file" "$state_dir/settled/"
  done
  return 1
}

# Retires the saves of every server that is gone, not only the one on offer: a server that died while an older save was
# still on offer is not offered later.
settle_saves() {
  local file id
  id=$(server_id)
  for file in "$state_dir"/servers/*.save; do
    [[ -e $file && $(basename "$file" .save) != "$id" ]] && mv "$file" "$state_dir/settled/"
  done
  # As resurrect does with its own: the newest five, and anything under 30 days old.
  find "$state_dir/settled" -name '*.save' -printf '%T@\t%p\n' | sort -rn | tail -n +6 | cut -f2- |
    while IFS= read -r file; do find "$file" -mtime +30 -delete; done
}

# Ends every restore. The offer is dropped only once this server's own save holds what came back beside what was running.
save_and_settle() {
  local id
  if id=$(server_id) && save_server "$id" restoring; then
    settle_saves
  else
    say "The restored sessions could not be saved again, so the earlier save stays on offer."
    return 1
  fi
}

# Prints the saved sessions whose names are free.
missing_sessions() {
  local name
  while IFS= read -r name; do
    has_session "$name" || printf '%s\n' "$name"
  done < <(awk -F'\t' '($1 == "pane" || $1 == "grouped_session") && !seen[$2]++ { print $2 }' "$1")
}

## Restoring

unfinished_sessions() {
  live_tmux list-sessions -F '#{session_name}' 2>/dev/null | grep "^$unfinished"
}

drop_unfinished_sessions() {
  local name
  while IFS= read -r name; do
    [[ -n $name ]] && live_tmux kill-session -t "=$name" 2>/dev/null
  done < <(unfinished_sessions)
  # The server exits with its last session, and a client that starts meanwhile would reach the dying one.
  live_tmux list-sessions &>/dev/null || wait_for_server_exit
}

# A killed restore leaves sessions under temporary names, which the save still holds and a new attempt rebuilds, and
# renamed ones whose conversations were not reopened yet, which carry a mark.
finish_interrupted_restore() {
  server_id >/dev/null || return 0
  [[ -z $(unfinished_sessions) ]] || drop_unfinished_sessions
  resume_marked_panes
}

# Writes the part of a save that holds the missing sessions, under temporary names, and "<temporary><tab><real>" lines.
# resurrect targets sessions by bare name, which tmux also matches by prefix: restoring "uphill" beside a running
# "uphill-site" would rename that one's windows.
write_partial_layout() {
  local save=$1 layout=$2 names=$3
  missing_sessions "$save" | awk -v prefix="$unfinished" '{ printf "%s%04d\t%s\n", prefix, NR, $0 }' >"$names" || return 1
  awk '
    BEGIN { FS = OFS = "\t" }
    NR == FNR { temporary[$2] = $1; next }
    $1 !~ /^(grouped_session|pane|window)$/ || !($2 in temporary) { next }
    $1 == "grouped_session" { if (!($3 in temporary)) next; $3 = temporary[$3] }
    { $2 = temporary[$2]; print }
  ' "$names" "$save" >"$layout"
}

# Remembers each conversation on its new pane, so it survives the renames and a kill before the resume.
mark_claude_panes() {
  local save=$1 names=$2 temporary real session window pane json id pane_id
  local -A temporary_of=() placed=()
  while IFS=$tab read -r temporary real; do temporary_of[$real]=$temporary; done <"$names"
  while IFS=$tab read -r _ session window pane json; do
    [[ -n ${temporary_of[$session]-} ]] || continue
    pane_id=$(live_tmux display-message -p -t "=${temporary_of[$session]}:$window.$pane" '#{pane_id}' 2>/dev/null)
    [[ -n $pane_id ]] || continue
    id=$(jq -r .id <<<"$json")
    if [[ -n ${placed[$id]-} ]]; then json=$(jq -c '. + {duplicate: true}' <<<"$json"); fi
    placed[$id]=1
    live_tmux set-option -p -t "$pane_id" @claude_to_resume "$json"
  done < <(grep '^claude' "$save")
}

# Restores the sessions of a save whose names are free. Fails when any of them did not come back whole; such a session is
# dropped, so its name stays free for the next attempt.
restore_save() {
  local save=$1 temporary real incomplete status=0
  local layout=$work/restore/last names=$work/names
  mkdir -p "$work/restore" && write_partial_layout "$save" "$layout" "$names" || return 1

  # The same path with and without a server: the placeholder keeps the server up until the first session has its name.
  command tmux new-session -d -s "$placeholder" 'exec sleep infinity' 9>&- || return 1
  run_resurrect restore.sh "$work/restore"
  mark_claude_panes "$save" "$names"

  incomplete=$(comm -23 <(awk -F'\t' '$1 == "pane" { print $2 FS $3 FS $6 }' "$layout" | sort) \
    <(live_tmux list-panes -a -F "#{session_name}$tab#{window_index}$tab#{pane_index}" 2>/dev/null | sort) | cut -f1)
  while IFS=$tab read -r temporary real; do
    if ! has_session "$temporary" || grep -qx "$temporary" <<<"$incomplete"; then
      # A grouped session whose main session is in use is left out on purpose.
      grep -q "$tab$temporary$tab" "$layout" || continue
      say "Session '$real' could not be restored."
      status=1
    # The height resurrect's sessions start with would also be that of every window opened later without a terminal.
    elif ! live_tmux set-option -u -t "=$temporary:" default-size \; rename-session -t "=$temporary" -- "$real" 2>/dev/null; then
      if has_session "$real"; then
        say "Session '$real' was created meanwhile, so the saved one is left out."
      else
        status=1
      fi
    fi
  done <"$names"
  drop_unfinished_sessions
  server_id >/dev/null || return 1
  resume_marked_panes
  return "$status"
}

## Claude conversations

# Sent as text to the pane's own shell, whose PATH holds the shim that runs agents in agents.slice.
type_in_pane() { live_tmux send-keys -t "$1" -l -- "$2" \; send-keys -t "$1" Enter; }

conversation_exists() { compgen -G "$claude_dir/projects/*/$1.jsonl" >/dev/null; }

# A line editor turns canonical mode off while it waits for input. A shell without one never does.
shell_takes_input() { [[ $(stty -a -F "$1" 2>/dev/null) == *-icanon* ]]; }

resume_in_pane() {
  local pane_id=$1 json=$2 is_open=$3 id cwd name reason=
  id=$(jq -r .id <<<"$json")
  # The x keeps a newline at the end of a folder name, which $() would strip.
  cwd=$(jq -j '(.cwd // "") + "x"' <<<"$json")
  cwd=${cwd%x}
  name=$(jq -r '.name // .id | gsub("[[:cntrl:]]"; " ")' <<<"$json")
  if [[ ! $id =~ ^[0-9a-fA-F-]{36}$ ]]; then
    reason='its id is not valid'
  elif [[ $(jq -r '.duplicate // false' <<<"$json") == true ]]; then
    reason='it was open in another pane too, and is reopened there'
  elif [[ -n $is_open ]]; then
    reason='it is already open'
  elif ! conversation_exists "$id"; then
    reason='its transcript is gone'
  elif [[ ! -d $cwd ]]; then
    reason="its folder is gone: ${cwd:-unknown}"
  fi
  # Cleared before typing: a run killed in between would leave the next one to type the command a second time.
  if [[ -n $reason ]]; then
    live_tmux set-option -pu -t "$pane_id" @claude_to_resume
    reason="Claude conversation $name ($id) was not reopened: $reason"
    type_in_pane "$pane_id" "echo ${reason@Q}"
  else
    live_tmux set-option -p -t "$pane_id" @claude_expected "$json" \; set-option -pu -t "$pane_id" @claude_to_resume
    # The shell clears the mark itself, since a save may never see a Claude that is closed within minutes.
    type_in_pane "$pane_id" "cd -- ${cwd@Q} && claude --resume $id; tmux set -pu -t '$pane_id' @claude_expected"
  fi
}

# Reopens the conversation of every marked pane once its shell takes input. A pane still running something at the
# deadline (resurrect restarts editors and pagers) keeps what it runs, and busy_notice names its conversation.
resume_marked_panes() {
  local pane_id pane_pid pane_tty json id deadline parents
  local -A marked=() pid_of=() tty_of=() idle_since=() busy=() open=()
  while IFS=$tab read -r pane_id pane_pid pane_tty; do
    json=$(live_tmux show-options -pqv -t "$pane_id" @claude_to_resume)
    [[ -n $json ]] || continue
    marked[$pane_id]=$json pid_of[$pane_id]=$pane_pid tty_of[$pane_id]=$pane_tty
  done < <(live_tmux list-panes -a -F "#{pane_id}$tab#{pane_pid}$tab#{pane_tty}" 2>/dev/null)
  ((${#marked[@]})) || return 0
  say "Reopening ${#marked[@]} Claude conversation(s)..."

  deadline=$((SECONDS + shell_ready_secs))
  while ((${#marked[@]} && SECONDS < deadline)); do
    # Without the process list every pane would look idle, so none is typed into.
    if ! parents=$(ps -eo ppid=); then
      sleep 0.2
      continue
    fi
    busy=() open=()
    while read -r pane_pid; do busy[$pane_pid]=1; done <<<"$parents"
    while IFS=$tab read -r _ id _; do open[$id]=1; done < <(running_claudes)
    for pane_id in "${!marked[@]}"; do
      if [[ -n ${busy[${pid_of[$pane_id]}]-} ]]; then
        idle_since[$pane_id]=
        continue
      fi
      idle_since[$pane_id]=${idle_since[$pane_id]:-$SECONDS}
      if shell_takes_input "${tty_of[$pane_id]}" || ((SECONDS - idle_since[$pane_id] >= 5)); then
        id=$(jq -r .id <<<"${marked[$pane_id]}")
        resume_in_pane "$pane_id" "${marked[$pane_id]}" "${open[$id]-}"
        unset "marked[$pane_id]"
      fi
    done
    sleep 0.2
  done
  ((${#marked[@]})) || return 0
  for pane_id in "${!marked[@]}"; do
    live_tmux set-option -p -t "$pane_id" @claude_expected "${marked[$pane_id]}" \; set-option -pu -t "$pane_id" @claude_to_resume
    busy_notice+=" $(jq -r '"\(.name // "unnamed" | gsub("[[:cntrl:]]"; " ")) (\(.id))"' <<<"${marked[$pane_id]}")"
  done
  busy_notice="Not reopened, their panes are busy:$busy_notice"
  say "$busy_notice"
}

## Openers

drop_typed_keys() { while read -rsn1 -t 0.05; do :; done; }

# Succeeds to restore, fails with 1 to start fresh and with 2 when the terminal is gone.
ask_to_restore() {
  local save=$1 count=$2 saved_at when seconds_left key_status
  saved_at=$(awk -F'\t' '$1 == "saved_at" { print $2; exit }' "$save")
  when=$(date -d "@$saved_at" +%H:%M)
  [[ $(date -d "@$saved_at" +%F) == $(date +%F) ]] || when="$(date -d "@$saved_at" +%F) $when"
  # Keys typed before the question was on screen are no answer to it.
  drop_typed_keys
  for ((seconds_left = prompt_secs; seconds_left > 0; seconds_left--)); do
    printf '\r\e[KRestore %d session%s saved at %s? Restoring in %d, any key starts fresh. ' \
      "$count" "$([[ $count == 1 ]] || echo s)" "$when" "$seconds_left"
    read -rsn1 -t 1
    key_status=$?
    if ((key_status == 0)); then
      # An arrow key sends more than one character.
      drop_typed_keys
      echo
      return 1
    fi
    # read reports its timeout above 128; anything else is the end of input.
    ((key_status > 128)) || return 2
  done
  echo
}

offer_restore() {
  local save count
  # Also ahead of finishing an interrupted restore, which without jq would drop its conversations.
  have_jq || {
    say "jq is missing or broken, so the previous sessions cannot be restored."
    return 1
  }
  take_lock -n
  case $? in
  0) ;;
  2)
    say "Waiting for a restore or save that is already running..."
    take_lock -w "$lock_wait_secs" || return 1
    ;;
  *) return 1 ;;
  esac
  finish_interrupted_restore
  save=$(pending_save) || return 0
  count=$(missing_sessions "$save" | grep -c .)
  if ((count == 0)); then
    save_and_settle
    return
  fi
  ask_to_restore "$save" "$count"
  case $? in
  0)
    echo "Restoring..."
    restore_save "$save" && save_and_settle
    ;;
  1)
    settle_saves
    say "Starting fresh. The save stays in $state_dir/settled/$(basename "$save")"
    ;;
  *) exit 1 ;;
  esac
}

# The session a layout creates is the session_name it sets, else its file name.
layout_session() {
  local name
  name=$(sed -nE 's/^[[:space:]]*session_name="([^"]+)".*/\1/p' "$layout_dir/$1.session.sh" 2>/dev/null | head -n 1)
  echo "${name:-$1}"
}

cmd_open() {
  local layout=${1-} session
  [[ -n $layout ]] || die "usage: restore.sh open <layout>"
  session=$(layout_session "$layout")
  # Whatever goes wrong with the restore, the opener still opens its session.
  if [[ -x $plugin/scripts/restore.sh && -t 0 ]] && ! offer_restore; then
    say "The previous sessions are offered again next time."
    sleep 3
  fi
  release_lock

  [[ -n $caller_tmux ]] && export TMUX=$caller_tmux
  if ! has_session "$session"; then
    # tmuxifier attaches by itself, which covers the notice.
    [[ -z $busy_notice ]] || sleep 5
    exec tmuxifier load-session "$layout"
  fi
  # The layout sets this when it creates the session, and a restore does not. The desktop finds the window by it.
  if [[ -z $(live_tmux show-options -qv -t "=$session:" set-titles-string) ]]; then
    live_tmux set-option -t "=$session:" set-titles-string "Tmux $session #{pane_current_command}"
  fi
  local show=(attach-session -t "=$session")
  [[ -z $caller_tmux ]] || show[0]=switch-client
  # Attaching covers what the terminal said so far. This stays until a key is pressed, and -C keeps the panes updating.
  [[ -z $busy_notice ]] || show+=(\; display-message -C -l -d 0 "$busy_notice")
  exec tmux "${show[@]}"
}

cmd_restore() {
  local save=${1-} status=0
  [[ -x $plugin/scripts/restore.sh ]] || die "tmux-resurrect is not installed (prefix + I installs it)"
  have_jq || die "jq is missing or broken, so nothing is restored"
  take_lock -w "$lock_wait_secs"
  case $? in
  0) ;;
  2) die "another restore is still running" ;;
  *) die "cannot write to $state_dir, so nothing is restored" ;;
  esac
  finish_interrupted_restore
  if [[ -z $save ]]; then
    save=$(pending_save) || {
      release_lock
      die "no save is waiting to be restored"
    }
  elif ! layout_is_complete "$save"; then
    release_lock
    die "not a complete save: $save"
  fi
  if [[ -n $(missing_sessions "$save") ]]; then restore_save "$save" || status=1; fi
  if ((status)); then
    :
  elif [[ $save -ef $(pending_save) ]]; then
    save_and_settle || status=1
  elif ! save_server "$(server_id)" restoring; then
    say "The restored sessions could not be saved again. $save still holds them."
    status=1
  fi
  release_lock
  return "$status"
}

case ${1-} in
save) cmd_save ;;
open) cmd_open "${2-}" ;;
restore) cmd_restore "${2-}" ;;
*) die "usage: restore.sh save | open <layout> | restore [<save>]" ;;
esac
