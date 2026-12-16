#!/usr/bin/env bash
# Tests for the context tag in statusline-command.sh and clear-context-tag.sh, on a throwaway tmux server: budget file
# and env points, tag and level options, write only on change, unset path, only-own-session clear, tmux gone.
set -u
unset CLAUDE_CONTEXT_BUDGET CLAUDE_CONTEXT_WIND_DOWN CLAUDE_CONTEXT_HANDOFF
dir="$(dirname "$0")/.."
failures=0
tmp=$(mktemp -d)
sock="ctxtest$$"
t() { tmux -L "$sock" -f /dev/null "$@"; }
trap 't kill-server 2>/dev/null; rm -rf "$tmp"' EXIT
mkdir "$tmp/state"
t new-session -d -s t || {
  echo "FAIL tmux server"
  exit 1
}
pane=$(t display -p '#{pane_id}')
path=$(t display -p '#{socket_path}')

check() {
  if [[ $2 == "$3" ]]; then echo "ok   $1"; else
    echo "FAIL $1: got '$2', want '$3'"
    failures=$((failures + 1))
  fi
}
render() { # $1 tokens, $2 session id, rest: env assignments
  local tokens=$1 sid=$2
  shift 2
  printf '{"cwd":"/tmp","session_id":"%s","context_window":{"context_window_size":1000000,"current_usage":{"input_tokens":%s}}}' "$sid" "$tokens" |
    env CLAUDE_CONTEXT_STATE_DIR="$tmp/state" TMUX="$path,1,0" TMUX_PANE="$pane" "$@" bash "$dir/../statusline-command.sh" >/dev/null
}
tag() { t display -p -t "$pane" '#{@claude_ctx}/#{@claude_ctx_level}/#{@claude_ctx_sid}'; }
clear_tag() { printf '{"session_id":"%s"}' "$1" | TMUX="$path,1,0" TMUX_PANE="$pane" bash "$dir/clear-context-tag.sh"; }

render 62000 s1 X=1
check "default budget, green" "$(tag)" "62K/green/s1"
render 240000 s1 X=1
check "wind-down point, yellow" "$(tag)" "240K/yellow/s1"
render 280000 s1 X=1
check "handoff point, red" "$(tag)" "280K/red/s1"
render 1200000 s1 X=1
check "a million is written as M" "$(tag)" "1M/red/s1"
echo 150000 >"$tmp/state/s1.budget"
render 120000 s1 X=1
check "budget file moves the points (hook formula)" "$(tag)" "120K/yellow/s1"
render 130000 s1 X=1
check "budget file, red" "$(tag)" "130K/red/s1"
echo junk >"$tmp/state/s1.budget"
render 240000 s1 X=1
check "bad budget file falls back to 300K" "$(tag)" "240K/yellow/s1"
rm "$tmp/state/s1.budget"
render 100000 s1 CLAUDE_CONTEXT_HANDOFF=90000 CLAUDE_CONTEXT_WIND_DOWN=50000
check "env points apply" "$(tag)" "100K/red/s1"

render 100000 s1 X=1
t set-hook -g after-set-option "run-shell -b 'echo w >>$tmp/writes'"
render 100000 s1 X=1
render 100000 s1 X=1
sleep 0.1
check "an unchanged value writes no option" "$(cat "$tmp/writes" 2>/dev/null | wc -l)" "0"
render 101000 s1 X=1
sleep 0.1
check "a changed value writes" "$([[ -s $tmp/writes ]] && echo yes)" "yes"
t set-hook -gu after-set-option
check "tag after rewrites" "$(tag)" "101K/green/s1"

clear_tag other
check "another session does not clear the tag" "$(tag)" "101K/green/s1"
clear_tag s1
check "its own session clears the tag" "$(tag)" "//"
render 62000 s1 X=1
render 0 s1 X=1
check "no usage unsets the tag" "$(tag)" "//"

render 62000 s1 TMUX_PANE=
check "no TMUX_PANE leaves tmux alone" "$(tag)" "//"
printf '{"cwd":"/tmp","session_id":"s1","context_window":{"context_window_size":1000000,"current_usage":{"input_tokens":62000}}}' |
  TMUX="/nonexistent,1,0" TMUX_PANE=%1 bash "$dir/../statusline-command.sh" >"$tmp/out" 2>&1
check "tmux gone: exit 0" "$?" "0"
check "tmux gone: footer still prints" "$(grep -c 62k "$tmp/out")" "1"

[[ $failures -eq 0 ]] || exit 1
