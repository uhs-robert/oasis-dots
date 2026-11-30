#!/usr/bin/env bash
# Starts one new orchestrator session: a new window in the caller's own tmux session (or the one --into names), in the
# main checkout of the current repo, running `claude -n <name>` with the prompt read from a file. Any agent may run it.
# Usage: spawn-orchestrator.sh <name> <prompt-file> [--model M] [--budget N] [--permission-mode auto] [--into S] [--role overseer]
#   <name>         the window name and the `claude -n` name; a `plans` session name such as df-help
#   <prompt-file>  absolute path to the first prompt; it must have text
#   --model M      passed to claude's --model. Pass the model the owner asked for. Without it claude picks its default.
#   --budget N     context budget in tokens, exported as CLAUDE_CONTEXT_BUDGET as launch.sh does
#   --permission-mode auto
#                  passed to claude. Without it the new session asks as any session does.
#   --into S       opens the window in tmux session S, which is made on the first call. The owner's client stays where
#                  it is, and the script prints the command that switches it.
#   --role overseer
#                  exported as CLAUDE_ORCH_ROLE, which /clear keeps. The name must start with `ov-`, because `plans
#                  handoff` knows an overseer by that prefix. The budget defaults to 500000.
# For two or more full-auto sessions in one new tmux session use ../fleet/launch.sh instead.
# Exit 0 on success, 2 on a bad argument or a name clash (nothing was created), 3 outside tmux, 4 when tmux failed.
#
# The caller's window keeps its name. guard-tmux-socket.sh blocks only a bare `tmux kill-server`, so this script
# needs no exception to it.
# The window command reads the prompt with $(cat 'file') instead of quoting the text, so it works under any
# default shell. The path is single-quoted with the POSIX escape, not printf %q, whose $'...' form is not POSIX.
set -uo pipefail
# shellcheck source=window-names.sh
source "$(dirname "${BASH_SOURCE[0]}")/window-names.sh"

usage() {
  echo "usage: spawn-orchestrator.sh <name> <prompt-file> [--model M] [--budget N] [--permission-mode auto] [--into S] [--role overseer]" >&2
  echo "  Pass --model with the model the owner asked for; without it claude uses its default." >&2
  exit 2
}
refuse() {
  echo "spawn-orchestrator.sh: $*" >&2
  exit 2
}

[[ $# -ge 2 ]] || usage
name=$1 file=$2
shift 2
model="" budget="" permission_mode="" into="" role=""
while (($#)); do
  case $1 in
  --model)
    [[ $# -ge 2 ]] || usage
    model=$2
    shift 2
    ;;
  --budget)
    [[ $# -ge 2 ]] || usage
    budget=$2
    shift 2
    ;;
  --permission-mode)
    [[ $# -ge 2 ]] || usage
    [[ $2 == auto ]] || refuse "the only permission mode is auto: $2"
    permission_mode=$2
    shift 2
    ;;
  --into)
    [[ $# -ge 2 ]] || usage
    # The grammar of fleet/watch.sh, so the watchdog can check every session made here.
    [[ $2 =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || refuse "bad tmux session name (letters, digits, _ and -): $2"
    into=$2
    shift 2
    ;;
  --role)
    [[ $# -ge 2 ]] || usage
    [[ $2 == overseer ]] || refuse "the only role is overseer: $2"
    role=$2
    shift 2
    ;;
  *) usage ;;
  esac
done

# valid_session_name also allows . and :, which tmux reads as target separators in -t session:window.
valid_session_name "$name" && [[ $name != *[.:]* ]] || refuse "bad window name: $name"
# The name must also pass the grammar of `plans` session names (validate.py SESSION), so the session can claim.
[[ $name =~ ^[a-z0-9][a-z0-9.]*(-[a-z0-9.]+)*-[a-z0-9]+$ ]] || refuse "not a plans session name (like df-help): $name"
if [[ $role == overseer ]]; then
  [[ $name == ov-* ]] || refuse "an overseer's name starts with ov-: $name"
  budget=${budget:-500000}
fi
# A bare -t target could then mean the session or the window.
[[ $name != "$into" ]] || refuse "window name equals the tmux session name: $name"
[[ -z $model ]] || [[ $model =~ ^[A-Za-z0-9][]A-Za-z0-9._:/[-]*$ ]] || refuse "bad model: $model"
[[ -z $budget ]] || [[ $budget =~ ^[1-9][0-9]*$ ]] || refuse "the budget must be a number of tokens: $budget"
[[ $file == /* && $file != *$'\n'* ]] || refuse "the prompt path must be absolute and on one line: $file"
{ [[ -s $file ]] && grep -q . "$file"; } || refuse "no prompt file, or it has no text: $file"
[[ -n ${TMUX:-} && -n ${TMUX_PANE:-} ]] || {
  echo "spawn-orchestrator.sh: not inside tmux; ask the owner to start the session by hand" >&2
  exit 3
}

# The first entry of the worktree list is the main checkout, also for a submodule or a --separate-git-dir repo.
main_checkout=$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')
[[ -n $main_checkout ]] || refuse "not in a git repository"
session=$(tmux display-message -p -t "$TMUX_PANE" '#S') || {
  echo "spawn-orchestrator.sh: could not read the tmux session" >&2
  exit 4
}

if existing=$(tmux list-windows -a -F '#{window_name}' 2>/dev/null); then
  ! grep -qxF -- "$name" <<<"$existing" || refuse "a tmux window named $name exists"
  [[ -z $into ]] || ! grep -qxF -- "$into" <<<"$existing" || refuse "a tmux window has the session name $into"
fi

quoted=${file//\'/\'\\\'\'}
command="claude -n $name"
[[ -z $permission_mode ]] || command="$command --permission-mode $permission_mode"
[[ -z $model ]] || command="$command --model '$model'"
command="$command \"\$(cat '$quoted')\"; exec \${SHELL:-bash}"
[[ -z $budget ]] || command="CLAUDE_CONTEXT_BUDGET=$budget $command"
[[ -z $role ]] || command="CLAUDE_ORCH_ROLE=$role $command"

window_args=(-n "$name" -c "$main_checkout" "$command")
open_window() { # <tmux target session>
  tmux new-window -d -t "$1" "${window_args[@]}"
}
open_in_named_session() {
  local new_session_error
  # No check for the session first: another start can make it between a check and new-session. new-session fails on a
  # session that exists, and then the window goes there.
  new_session_error=$(tmux new-session -d -s "$into" "${window_args[@]}" 2>&1) && return 0
  # The = keeps tmux from taking a session whose name only starts with $into.
  open_window "=$into:" && return 0
  echo "$new_session_error" >&2
  return 1
}
if [[ -n $into ]]; then
  session=$into
  open_in_named_session
else
  open_window "$session:"
fi || {
  echo "spawn-orchestrator.sh: could not create the window" >&2
  exit 4
}
echo "opened window $name in tmux session $session"
[[ -z $into ]] || echo "tmux switch-client -t $into"
