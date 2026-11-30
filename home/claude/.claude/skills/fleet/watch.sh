#!/usr/bin/env bash
# One check of a fleet's sessions, for a planner that sleeps between checks and wakes only on a problem.
# Usage: watch.sh <fleet-session> <project>
#        watch.sh --nudge <fleet-session> <project> <name>
# Output, and the exit status is 0 for all of these:
#   ok             every session is moving or already handled; the planner's loop keeps sleeping
#   all finished   every fleet session is finished and no approved doc without `waiting_on` lacks an owner; a piece with
#                  `waiting_on` set is held or blocked, so it counts as finished
#   one line per problem, each wakes the planner once per stall:
#     STUCK <name>    idle with an empty prompt box, no activity for the stuck time, an unfinished piece (`building`,
#                     `review` or `approved`) with `waiting_on` empty
#     PROMPT <name>   waits on a permission prompt; never answered by this script
#     EXITED <name>   left claude with no unfinished pieces
#     LOST <name>     left claude while it still owns unfinished pieces; never counts as finished
#     STOPPED <fleet> the fleet's tmux session is gone
#     HUNG <name> <pid> <elapsed>
#                     a test or e2e runner started from a worktree of the session runs past the hung time
#     CI_RED <repo> <run url>
#                     the latest completed CI run on the repo's default branch failed; reported once per head sha
# A window named <name>-done that owns no docs is a replaced session: it raises nothing and does not hold up finishing.
# A stall that was reported prints `ok` on later checks until the pane or the progress moves again, so a loop that
# restarts after the planner handled it does not wake on it twice. The state between checks is
# <main checkout>/.logs/<project>/fleet-watch-<fleet>.state, with a lock of the same stem. The log is fleet-watch.md
# beside it: a line per session per check, and each problem.
# Settings (environment): FLEET_STUCK_SECONDS (1800), FLEET_HUNG_SECONDS (7200), FLEET_NUDGE_TEXT, FLEET_ALL_PROJECTS (set to 1 to find a
# session's docs in every plan project, for a fleet whose pieces span projects; <project> still names the log),
# FLEET_STANDING (set to 1 for a session of standing overseers, where an empty queue is normal: `ok` replaces `all
# finished`, so the loop does not end on it. Nothing then ends the loop while the tmux session stays, so stop it by
# hand when no overseer remains), FLEET_PROC_DIR (/proc; where a process's cwd link is read, so a test can fake it).
#
# Stuck means: the pane shows an empty prompt box, nothing moved in the pane, no commit on the session's branches and
# no change to its plan docs, .logs folders or branch worktree for the stuck time, and the session owns an unfinished
# piece (`building`, `review` or `approved` status) that is not waiting on anything (`waiting_on` empty). The stuck time spans several checks, so the
# state file carries when the pane last changed.
#
# Hung means: a process of a test or e2e runner (node --test, npm test, npm run e2e, just test, labwc, or betterbird
# or thunderbird on a /tmp profile) whose cwd is inside a worktree of the session, or whose command line names one,
# runs longer than the hung time. The owner's own Betterbird and Firefox never match. The state file keeps the pids
# already reported, so a hung run wakes the planner once.
#
# CI red means: `gh run list` on the default branch shows its latest completed run failed. The state file keeps the
# head sha reported. The check is skipped when gh is missing or offline.
#
# Never types into a pane by default. The planner nudges through SendMessage. `--nudge` is the fallback for a session
# that holds SendMessage for approval: it types the nudge text into the named window, only when that window is idle
# with an empty prompt box and a claude process below it, and logs the nudge.
# Like launch.sh, a sanctioned use of the owner's tmux server, since guard-tmux-socket.sh does not look inside scripts.
set -uo pipefail
# shellcheck source=claude-runs-in.sh
source "$(dirname "${BASH_SOURCE[0]}")/claude-runs-in.sh"

mode=check
if [[ ${1:-} == --nudge ]]; then
  mode=nudge
  shift
fi
usage() {
  echo "usage: watch.sh <fleet-session> <project> | watch.sh --nudge <fleet-session> <project> <name>" >&2
  exit 2
}
if [[ $mode == nudge ]]; then
  [[ $# -eq 3 ]] || usage
  target=$3
  [[ $target =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || {
    echo "watch.sh: bad window name" >&2
    exit 2
  }
else
  [[ $# -eq 2 ]] || usage
fi
fleet=$1 project=$2
[[ $fleet =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ && $project =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || {
  echo "watch.sh: bad fleet session or project name" >&2
  exit 2
}
stuck_seconds=${FLEET_STUCK_SECONDS:-1800}
hung_seconds=${FLEET_HUNG_SECONDS:-7200}
proc_dir=${FLEET_PROC_DIR:-/proc}
nudge_text=${FLEET_NUDGE_TEXT:-"Fleet watchdog: you look idle while a piece of yours is unfinished (building, review or approved). Continue it, or set waiting_on and say why you are held."}

git_common_dir=$(git rev-parse --path-format=absolute --git-common-dir) || {
  echo "watch.sh: not in a git repository" >&2
  exit 2
}
main_checkout=$(dirname "$git_common_dir")
log_dir=$main_checkout/.logs/$project
# --owner already scopes the docs to one session, so dropping --project loses nothing.
project_filter=(--project "$project")
[[ ${FLEET_ALL_PROJECTS:-} == 1 ]] && project_filter=()
mkdir -p "$log_dir"
log_file=$log_dir/fleet-watch.md
state_file=$log_dir/fleet-watch-$fleet.state
[[ -e $log_file ]] || printf '# Fleet watch: %s\n\n' "$fleet" >"$log_file"

# One check per fleet at a time, so two of them never report the same stall. State and lock are per fleet, because
# two fleets can work on the same project.
lock_file=$log_dir/fleet-watch-$fleet.lock
exec 9>"$lock_file"
flock -n 9 || {
  if [[ $mode == nudge ]]; then
    echo "NOT NUDGED: a check holds the lock, try again"
    exit 1
  fi
  # The other check reports the problems, so this one has nothing to add.
  echo ok
  exit 0
}

log() { printf -- '- %s %s\n' "$(date +%FT%T)" "$*" >>"$log_file"; }

# Per window, from the state file: the pane hash, when it last changed, whether the session ever owned a piece, and
# the hash and time at which a stall event was last handled (acted_*).
declare -A hash changed_at ever_owned acted_hash acted_at
# Reported hung pids (pid -> session, pid -> process start time) and the last reported red head sha per repo. They ride in the state file as
# `@hung` and `@ci` rows, apart from the per-window rows.
declare -A hung_reported hung_start ci_reported
# The unowned approved docs that block finishing, since when the same set has stood, and whether it was reported. One
# `@waiting` row.
waiting_set='' waiting_since=0 waiting_acted=0
load_state() {
  local name h c e ah aa
  [[ -f $state_file ]] || return 0
  while IFS=$'\t' read -r name h c e ah aa; do
    [[ -n $name ]] || continue
    if [[ $name == @hung ]]; then
      # Rows from before the start time was kept have it empty: they match any start.
      hung_reported[$h]=$c hung_start[$h]=$e
      continue
    elif [[ $name == @ci ]]; then
      ci_reported[$h]=$c
      continue
    elif [[ $name == @waiting ]]; then
      [[ $h == - ]] && h=
      waiting_set=$h waiting_since=$c waiting_acted=$e
      continue
    fi
    # An empty field is stored as "-": read with a tab separator folds empty fields and shifts the rest.
    [[ $ah != - ]] || ah=
    hash[$name]=$h changed_at[$name]=$c ever_owned[$name]=$e acted_hash[$name]=$ah acted_at[$name]=$aa
  done <"$state_file"
}
save_state() {
  local name pid repo
  {
    for name in "${!changed_at[@]}"; do
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "${hash[$name]:-}" "${changed_at[$name]:-0}" "${ever_owned[$name]:-0}" "${acted_hash[$name]:--}" "${acted_at[$name]:-0}"
    done
    for pid in "${!hung_reported[@]}"; do printf '@hung\t%s\t%s\t%s\n' "$pid" "${hung_reported[$pid]}" "${hung_start[$pid]:-}"; done
    printf '@waiting\t%s\t%s\t%s\n' "${waiting_set:--}" "$waiting_since" "$waiting_acted"
    for repo in "${!ci_reported[@]}"; do printf '@ci\t%s\t%s\n' "$repo" "${ci_reported[$repo]}"; done
  } >"$state_file.tmp" && mv "$state_file.tmp" "$state_file"
}

# The newest sign of work by the owner of these docs: a commit on its branch, or a change to a plan doc or .logs file.
# The worktree where a branch is checked out, if any.
worktree_of() { # <branch>
  git -C "$main_checkout" worktree list --porcelain 2>/dev/null |
    awk -v b="refs/heads/$1" '/^worktree /{p=substr($0, 10)} $1 == "branch" && $2 == b {print p; exit}'
}

# A session can wait on its own background build for longer than the stuck time with no commit, so a file changed
# in the worktree of its branch counts as work too. One recent file is enough, so find stops at the first.
latest_progress() { # <json of the session's docs>
  local best=0 t id branch path doc_project worktree
  while IFS=$'\x1f' read -r id branch path doc_project; do
    worktree=
    [[ -z $branch || $branch == none ]] || worktree=$(worktree_of "$branch")
    for t in $(stat -c %Y "$path" 2>/dev/null) \
      $(find "$main_checkout/.logs/$doc_project/$id" -type f -printf '%Ts\n' 2>/dev/null) \
      $([[ -n $branch && $branch != none ]] && git -C "$main_checkout" log -1 --format=%ct "$branch" -- 2>/dev/null) \
      $([[ -n $worktree ]] && find "$worktree" \( -name .git -o -name node_modules \) -prune -o -type f -newermt "@$(($(date +%s) - stuck_seconds))" -printf '%Ts\n' -quit 2>/dev/null); do
      ((t > best)) && best=$t
    done
  done < <(jq -r '.[] | [.id, .branch, .path, .project] | join("\u001f")' <<<"$1")
  echo "$best"
}

# The last prompt box line of the pane is empty: the owner or the session left no typed text there.
prompt_box_empty() {
  local line
  line=$(grep '^❯' <<<"$1" | tail -n 1) || return 1
  # The real prompt box follows the ❯ with a no-break space, which [[:space:]] does not match in every locale.
  line=${line#❯}
  line=${line//$'\xc2\xa0'/ }
  [[ $line =~ ^[[:space:]]*$ ]]
}

hash_of() { printf '%s' "$1" | cksum | cut -d' ' -f1; }

# The worktrees of the branches of a session's docs, one per line.
session_worktrees() { # <json of the session's docs>
  local branch
  while IFS= read -r branch; do
    [[ -z $branch || $branch == none ]] || worktree_of "$branch"
  done < <(jq -r '.[].branch' <<<"$1") | sort -u
}

# node runs the test runner when --test is among its own options, before the script entry point: `node server.js --test`
# passes --test to the script. Options that take a value hide the next word from the entry point check.
node_runs_tests() { # <node's arguments>
  while (($#)); do
    case $1 in
    --test) return 0 ;;
    -r | --require | --import | --loader | --experimental-loader | -e | --eval | -p | --print | -C | --conditions) shift ;;
    -*) ;;
    *) return 1 ;;
    esac
    shift
  done
  return 1
}

# A test or e2e runner, judged by the program itself (the basename of the first word). A wrapper shell, timeout,
# unshare or a claude whose prompt mentions "just test" has another program, so it never matches. The owner's own
# Betterbird has no /tmp profile and Firefox is not a runner, so neither matches.
is_runner() { # <command line>
  local -a w
  read -ra w <<<"$1"
  case ${w[0]##*/} in
  node) node_runs_tests "${w[@]:1}" ;;
  npm | pnpm | yarn | bun) [[ ${w[1]:-} == @(test|e2e) || (${w[1]:-} == run && ${w[2]:-} == @(test|e2e)) ]] ;;
  just) [[ ${w[1]:-} == @(test|e2e) ]] ;;
  labwc) true ;;
  betterbird | thunderbird) [[ " ${w[*]:1} " =~ \ --?profile[\ =]/tmp/ ]] ;;
  *) false ;;
  esac
}

# The start time of a process in clock ticks since boot, field 22 of its stat file, so a pid that a new process reuses
# differs from the one reported. Empty when the file is unreadable. The name field may hold spaces, so cut at its ")".
proc_start() { # <pid>
  local stat
  local -a f
  stat=$(cat "$proc_dir/$1/stat" 2>/dev/null) || return 0
  read -ra f <<<"${stat##*) }"
  echo "${f[19]:-}"
}

format_elapsed() { printf '%dh%02dm' $(($1 / 3600)) $(($1 % 3600 / 60)); }

# Runners past the hung time that belong to the session by cwd or by a worktree path on the command line, not yet
# reported. $ps_out is the pass's one process listing: pid, parent pid, elapsed seconds, command line. A match whose
# ancestor also matched is skipped, so one hung process tree (just -> bash -> npm -> node) is one line.
check_hung() { # <name> <json of the session's docs>
  local worktrees pid ppid elapsed args cwd wt up hops start
  local -A match_elapsed=() match_args=() parent_of=()
  worktrees=$(session_worktrees "$2")
  [[ -n $worktrees ]] || return 0
  while read -r pid ppid elapsed args; do
    [[ $elapsed =~ ^[0-9]+$ ]] || continue
    parent_of[$pid]=$ppid
    ((elapsed > hung_seconds)) || continue
    is_runner "$args" || continue
    cwd=$(readlink "$proc_dir/$pid/cwd" 2>/dev/null)
    while IFS= read -r wt; do
      if [[ $cwd == "$wt" || $cwd == "$wt"/* || $args == *"$wt"/* || $args == *"$wt "* || $args == *"$wt" ]]; then
        match_elapsed[$pid]=$elapsed match_args[$pid]=$args
        break
      fi
    done <<<"$worktrees"
  done <<<"$ps_out"
  for pid in "${!match_elapsed[@]}"; do
    # The hop limit guards against a cycle in a malformed listing.
    up=${parent_of[$pid]:-} hops=0
    while [[ $up =~ ^[0-9]+$ ]] && ((up > 1 && hops++ < 64)); do
      [[ -z ${match_elapsed[$up]:-} ]] || continue 2
      up=${parent_of[$up]:-}
    done
    start=$(proc_start "$pid")
    if [[ -n ${hung_reported[$pid]:-} && (-z $start || -z ${hung_start[$pid]:-} || $start == "${hung_start[$pid]}") ]]; then
      hung_start[$pid]=$start
      continue
    fi
    log "$1 HUNG pid $pid runs $(format_elapsed "${match_elapsed[$pid]}"): ${match_args[$pid]}"
    problems+=("HUNG $1 $pid $(format_elapsed "${match_elapsed[$pid]}")")
    hung_reported[$pid]=$1 hung_start[$pid]=$start
  done
}

# Pids that no longer run are forgotten, so a reused pid is reported again.
forget_dead_hung() {
  local pid
  # An empty listing is a failed ps, not a machine with no processes.
  [[ -n $ps_out ]] || return 0
  for pid in "${!hung_reported[@]}"; do
    awk -v p="$pid" '$1 == p {found = 1} END {exit !found}' <<<"$ps_out" || unset "hung_reported[$pid]" "hung_start[$pid]"
  done
}

# The latest completed run on the default branch failed, and its head sha was not reported yet. Skipped quietly when
# gh is missing, offline or answers nothing usable.
check_ci() {
  local repo_info repo branch run conclusion url sha
  command -v gh >/dev/null || return 0
  repo_info=$(cd "$main_checkout" && timeout 30 gh repo view --json nameWithOwner,defaultBranchRef 2>/dev/null) || return 0
  repo=$(jq -r '.nameWithOwner // empty' <<<"$repo_info" 2>/dev/null)
  branch=$(jq -r '.defaultBranchRef.name // empty' <<<"$repo_info" 2>/dev/null)
  [[ -n $repo && -n $branch ]] || return 0
  run=$(cd "$main_checkout" && timeout 30 gh run list --branch "$branch" --status completed --limit 1 --json conclusion,url,headSha 2>/dev/null) || return 0
  IFS=$'\t' read -r conclusion url sha < <(jq -r '.[0] // empty | [.conclusion, .url, .headSha] | join("\t")' <<<"$run" 2>/dev/null)
  [[ -n ${sha:-} ]] || return 0
  if [[ $conclusion != @(failure|timed_out|startup_failure) ]]; then
    # A green run forgets the red one, so a later red run on a re-run sha reports again.
    [[ $conclusion != success ]] || unset "ci_reported[$repo]"
    return 0
  fi
  [[ ${ci_reported[$repo]:-} != "$sha" ]] || return 0
  log "CI_RED $repo $url (head $sha)"
  problems+=("CI_RED $repo $url")
  ci_reported[$repo]=$sha
}

# The fallback for SendMessage: the guarded typing of the nudge text into one window of the fleet session.
nudge() { # <window name>
  local row pane dead pane_pid text
  load_state
  row=$(tmux list-windows -t "=$fleet" -F '#{pane_id}|#{window_name}|#{pane_dead}|#{pane_pid}' 2>/dev/null |
    awk -F'|' -v n="$1" '$2 == n {print; exit}')
  [[ -n $row ]] || {
    echo "NOT NUDGED $1: no such window in $fleet"
    return 1
  }
  IFS='|' read -r pane _ dead pane_pid <<<"$row"
  text=$(tmux capture-pane -p -t "$pane" 2>/dev/null)
  if [[ $dead == 1 ]] || ! claude_runs_in "$pane_pid"; then
    echo "NOT NUDGED $1: no claude process in the pane"
  elif grep -qE 'Do you want to|❯ 1\. |\(y/n\)' <<<"$(tail -n 15 <<<"$text")"; then
    echo "NOT NUDGED $1: a permission prompt is on screen"
  elif grep -qE '… \([0-9]+(m [0-9]+)?s' <<<"$text"; then
    echo "NOT NUDGED $1: the session is busy"
  elif ! prompt_box_empty "$text"; then
    echo "NOT NUDGED $1: text in the prompt box, or no prompt box"
  elif [[ -z ${acted_hash[$1]:-} || ${acted_hash[$1]} != "$(hash_of "$text")" ]]; then
    # The check that reported the stall stored the pane as it saw it. Any other pane is not that stall.
    echo "NOT NUDGED $1: the pane is not as the last check reported it stuck"
  else
    tmux send-keys -t "$pane" -l "$nudge_text" || return 1
    # Text and Enter in one call leaves the text unsent in the prompt box, so Enter follows after a pause.
    sleep 0.5
    tmux send-keys -t "$pane" Enter
    log "$1 NUDGE sent: $nudge_text"
    echo "NUDGED $1"
    return 0
  fi
  log "$1 NOT NUDGED"
  return 1
}

pass() {
  local now windows pane name dead pane_pid text new_hash docs ids active unfinished state quiet progress replaced_window
  now=$(date +%s)
  ps_out=$(ps -eo pid=,ppid=,etimes=,args= 2>/dev/null)
  windows=$(tmux list-windows -t "=$fleet" -F '#{pane_id}|#{window_name}|#{pane_dead}|#{pane_pid}' 2>/dev/null) || return 2
  load_state
  all_finished=1
  declare -A seen=()
  while IFS='|' read -r pane name dead pane_pid; do
    [[ -n $name ]] || continue
    seen[$name]=1
    text=$(tmux capture-pane -p -t "$pane" 2>/dev/null)
    new_hash=$(hash_of "$text")
    # A failed lookup is not an empty list: an empty list would read as "owns nothing" and let the fleet finish.
    if ! docs=$(plans ls --owner "$name" "${project_filter[@]}" --json 2>/dev/null) || [[ -z $docs ]]; then
      log "$name plans ls failed; session skipped this pass"
      all_finished=0
      continue
    fi
    ids=$(jq -r '[.[].id] | join(",")' <<<"$docs")
    # A handoff renames the replaced session's window to <name>-done, which owns no docs and has no work left to lose.
    if [[ $name == *-done && -z $ids ]]; then
      log "$name replaced, owns nothing"
      continue
    fi
    unfinished=$(jq '[.[] | select((.status == "building" or .status == "review" or .status == "approved") and .waiting_on == "")] | length' <<<"$docs")
    active=$unfinished
    [[ -z $ids ]] || ever_owned[$name]=1
    progress=$(latest_progress "$docs")

    # Moved since the last pass, or since a handled stall: the pane changed, or the piece's files did.
    if [[ ${hash[$name]:-} != "$new_hash" ]]; then
      [[ -z ${hash[$name]:-} ]] || state=busy
      changed_at[$name]=$now
    fi
    if [[ -n ${acted_hash[$name]:-} ]] && { [[ ${acted_hash[$name]} != "$new_hash" ]] || ((progress > ${acted_at[$name]:-0})); }; then
      acted_hash[$name]='' acted_at[$name]=0
    fi
    hash[$name]=$new_hash

    # tmux names the foreground process group by its leader, which for `sh -c "claude ...; exec zsh"` is the shell
    # even while claude runs, so the pane command says nothing. Only a claude process below the pane makes it a
    # session. Without one, the pane is the `exec zsh` after claude exited, and nothing is typed into it.
    if [[ $dead == 1 ]] || ! claude_runs_in "$pane_pid"; then
      state=exited
    elif grep -qE 'Do you want to|❯ 1\. |\(y/n\)' <<<"$(tail -n 15 <<<"$text")"; then
      state=prompt
    elif grep -qE '… \([0-9]+(m [0-9]+)?s' <<<"$text"; then
      state=busy
    elif [[ ${state:-} != busy ]]; then
      state=idle
    fi

    quiet=$((now - changed_at[$name]))
    ((progress > now - quiet)) && quiet=$((now - progress))
    if [[ $state == idle ]] && ((unfinished > 0 && quiet >= stuck_seconds)); then
      state=stuck
    fi
    log "$name $state pieces=${ids:--} active=$active quiet=$((quiet / 60))m"

    case $state in
    exited)
      if [[ -z ${acted_hash[$name]:-} ]]; then
        if ((active > 0)); then
          log "$name LOST claude exited with unfinished pieces: $ids"
          problems+=("LOST $name: claude exited with unfinished pieces: $ids")
        elif [[ ${ever_owned[$name]:-0} != 1 ]]; then
          log "$name LOST claude exited before its first claim"
          problems+=("LOST $name: claude exited before its first claim")
        else
          log "$name EXITED claude exited, no unfinished pieces"
          problems+=("EXITED $name: claude exited, no unfinished pieces")
        fi
        acted_hash[$name]=$new_hash acted_at[$name]=$now
      fi
      ;;
    prompt)
      if [[ -z ${acted_hash[$name]:-} ]]; then
        log "$name PROMPT waits on a permission prompt; not answered"
        problems+=("PROMPT $name: waits on a permission prompt, not answered")
        acted_hash[$name]=$new_hash acted_at[$name]=$now
      fi
      ;;
    stuck)
      if [[ -z ${acted_hash[$name]:-} ]]; then
        log "$name STUCK idle ${quiet}s with an unfinished piece: $ids"
        problems+=("STUCK $name: idle $((quiet / 60))m with an unfinished piece: $ids")
        acted_hash[$name]=$new_hash acted_at[$name]=$now
      fi
      ;;
    esac

    check_hung "$name" "$docs"

    # Finished: left claude with nothing unfinished, or went idle after owning pieces that are all merged, closed or
    # held or blocked (`waiting_on` set). A session that left claude with unfinished pieces is lost, not finished.
    if [[ $state == exited ]]; then
      ((active == 0)) && [[ ${ever_owned[$name]:-0} == 1 ]] || all_finished=0
    elif [[ $state != idle ]] || [[ ${ever_owned[$name]:-0} != 1 ]] || ((active > 0)); then
      all_finished=0
    fi
    state=
  done <<<"$windows"
  # A window that was there on an earlier check and is gone now: its pieces still count, so the fleet is not
  # finished on the windows that remain.
  for name in "${!changed_at[@]}"; do
    [[ -z ${seen[$name]:-} ]] || continue
    if ! docs=$(plans ls --owner "$name" "${project_filter[@]}" --json 2>/dev/null) || [[ -z $docs ]]; then
      log "$name window gone and plans ls failed"
      all_finished=0
      continue
    fi
    ids=$(jq -r '[.[].id] | join(",")' <<<"$docs")
    active=$(jq '[.[] | select((.status == "building" or .status == "review" or .status == "approved") and .waiting_on == "")] | length' <<<"$docs")
    # A window renamed to <name>-done was replaced, not closed before its first claim. Only docs it left behind count.
    replaced_window=$name-done
    [[ -z $ids && -z ${seen[$replaced_window]:-} ]] || ever_owned[$name]=1
    if ((active > 0)) || [[ ${ever_owned[$name]:-0} != 1 ]]; then
      all_finished=0
      if [[ -z ${acted_hash[$name]:-} ]]; then
        log "$name GONE window closed; unfinished pieces: ${ids:--}"
        problems+=("GONE $name: its window is closed, unfinished pieces: ${ids:--}")
        acted_hash[$name]=gone acted_at[$name]=$(date +%s)
      fi
    else
      acted_hash[$name]='' acted_at[$name]=0
    fi
  done
  # An idle session that finished a piece can sit behind a predecessor with no claim yet, so every session looks
  # finished while an approved doc still has no owner. Any such doc in the filter blocks finishing, no roster needed.
  if ((all_finished)); then
    local unowned
    if ! unowned=$(plans ls --status approved "${project_filter[@]}" --json 2>/dev/null) || [[ -z $unowned ]]; then
      log "plans ls for unowned approved docs failed; fleet not finished"
      all_finished=0
    elif ids=$(jq -r '[.[] | select(.status == "approved" and (.waiting_on // "") == "" and ((.owner_session // "") == "" or .owner_session == "none")) | .id] | join(",")' <<<"$unowned" 2>/dev/null); then
      if [[ -n $ids ]]; then
        log "waiting: $ids"
        all_finished=0
        # Nothing else wakes the planner for a doc no session owns, so a set that stands for the stuck time is reported once.
        if [[ $ids != "$waiting_set" ]]; then
          waiting_set=$ids waiting_since=$now waiting_acted=0
        elif ((waiting_acted == 0 && now - waiting_since >= stuck_seconds)); then
          problems+=("WAITING $ids: approved with no owner for $((now - waiting_since))s, so the fleet cannot finish")
          waiting_acted=1
        fi
      else
        waiting_set='' waiting_since=0 waiting_acted=0
      fi
    else
      log "unowned approved docs unreadable; fleet not finished"
      all_finished=0
    fi
  fi
  forget_dead_hung
  check_ci
  save_state
  return 0
}

problems=()
if [[ $mode == nudge ]]; then
  nudge "$target"
  exit $?
fi
pass
if (($? == 2)); then
  log "fleet session $fleet is gone"
  echo "STOPPED $fleet: the fleet's tmux session is gone"
  exit 0
fi
if ((${#problems[@]})); then
  printf '%s\n' "${problems[@]}"
elif ((all_finished)); then
  log "all fleet sessions finished"
  if [[ ${FLEET_STANDING:-} == 1 ]]; then echo ok; else echo "all finished"; fi
else
  echo ok
fi
