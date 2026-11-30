#!/usr/bin/env bash
# Runs spawn-orchestrator.sh against a private tmux server (-L, never the owner's default one) with a stand-in
# `claude`, then checks the window, the claude arguments, the refusals and that the caller's window keeps its name.
set -uo pipefail
skill=$(cd "$(dirname "$0")" && pwd)/../../skills/orchestrator-handoff
pass=0 fail=0

work=$(mktemp -d)
socket=spawn-orch-test-$$
export TMUX_TMPDIR=$work
unset TMUX TMUX_PANE CLAUDE_CONTEXT_BUDGET CLAUDE_ORCH_ROLE
t() { tmux -L "$socket" "$@"; }
cleanup() {
  t kill-server 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT

# The stand-in prints what claude was given, one argument per line, then stays alive.
mkdir "$work/bin"
cat >"$work/bin/claude" <<'STANDIN'
#!/bin/sh
echo "standin budget=${CLAUDE_CONTEXT_BUDGET:-none} args=$#"
echo "standin role=${CLAUDE_ORCH_ROLE:-none}"
for a in "$@"; do echo "arg:$a"; done
echo "standin end"
sleep 300
STANDIN
chmod +x "$work/bin/claude"

check() {
  local label=$1
  shift
  if "$@"; then
    echo "ok   $label"
    pass=$((pass + 1))
  else
    echo "FAIL $label"
    fail=$((fail + 1))
  fi
}
windows() { t list-windows -a -F '#{window_name}' | sort | tr '\n' ' '; }
not() { ! "$@"; }
# flag_has_value <pane text> <flag> <value>: the stand-in prints one argument per line, so the value follows its flag
flag_has_value() { grep -x -A1 -- "arg:$2" <<<"$1" | grep -qx -- "arg:$3"; }
has_name() { t list-windows -a -F '#{window_name}' | grep -qx "$1"; }
pane_of() { t capture-pane -p -t "$1"; }

PATH=$work/bin:$PATH t new-session -d -s main -c "$work" "sleep 300" || {
  echo "FAIL could not start the private tmux server"
  exit 1
}
git -C "$work" init -q
# shellcheck disable=SC2016 # the dollar sign is literal test text
printf '/orchestrator Start on the piece. Line one.\nsecond line with "quotes" and $dollar\n' >"$work/prompt.txt"

caller=$(t new-window -d -P -F '#{pane_id}' -n caller "sleep 300")
# spawn [env...] -- args: runs the script from the repo as the pane of the caller window
spawn() { (cd "$work" && TMUX=$(t display-message -p '#{socket_path},#{pid},0') TMUX_PANE=$caller PATH=$work/bin:$PATH "$skill/spawn-orchestrator.sh" "$@"); }
settle() { sleep 1; }
# pane_shows <target> <line>: waits up to 10 s until the pane holds that line
pane_shows() {
  for _ in $(seq 1 100); do
    ! pane_of "$1" 2>/dev/null | grep -qxF -- "$2" || return 0
    sleep 0.1
  done
  return 1
}
standin_ready() { pane_shows "$1" "standin end"; }

# A plain spawn: no model, no budget, no permission mode
spawn df-one "$work/prompt.txt" >/dev/null 2>&1
check "a good spawn exits 0" test $? -eq 0
settle
check "the window has the given name" has_name df-one
pane=$(pane_of '=main:=df-one')
check "claude gets -n <name> and the prompt as the only arguments" grep -q "standin budget=none args=3" <<<"$pane"
check "claude gets the name" grep -qx "arg:df-one" <<<"$pane"
# shellcheck disable=SC2016 # the dollar sign is literal test text
check "the prompt arrives as one argument, quotes and dollar intact" grep -qF 'second line with "quotes" and $dollar' <<<"$pane"
check "no permission mode flag" not grep -q -e --permission-mode <<<"$pane"
check "no role" grep -qx "standin role=none" <<<"$pane"
check "the window opens in the repo root" test "$(t display-message -p -t '=main:=df-one' '#{pane_current_path}')" = "$(realpath "$work")"
check "the caller keeps its name" test "$(t display-message -p -t "$caller" '#{window_name}')" = caller
check "the new window is not made active" test "$(t display-message -p -t '=main:=df-one' '#{window_active}')" = 0

# A bracketed model must not glob against a file in the cwd
touch "$work/opus1"
spawn df-six "$work/prompt.txt" --model 'opus[1m]' >/dev/null 2>&1
settle
check "a bracketed model reaches --model unglobbed" grep -qx "arg:opus\[1m\]" <<<"$(pane_of '=main:=df-six')"
rm "$work/opus1"

# Run from a linked worktree, the window still opens in the main checkout
git -C "$work" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$work" worktree add -q "$work/wt" -b wt-branch
(cd "$work/wt" && TMUX=$(t display-message -p '#{socket_path},#{pid},0') TMUX_PANE=$caller PATH=$work/bin:$PATH "$skill/spawn-orchestrator.sh" df-seven "$work/prompt.txt" >/dev/null 2>&1)
settle
check "from a linked worktree the window opens in the main checkout" test "$(t display-message -p -t '=main:=df-seven' '#{pane_current_path}')" = "$(realpath "$work")"

# With a model and a budget
spawn df-two "$work/prompt.txt" --model opus --budget 424242 >/dev/null 2>&1
check "a spawn with model and budget exits 0" test $? -eq 0
settle
pane=$(pane_of '=main:=df-two')
check "the budget reaches claude's environment" grep -q "standin budget=424242 args=5" <<<"$pane"
check "the model reaches --model" flag_has_value "$pane" --model opus
spawn df-three "$work/prompt.txt" --budget 1000 --model sonnet >/dev/null 2>&1
settle
check "the flags work in either order" grep -q "standin budget=1000 args=5" <<<"$(pane_of '=main:=df-three')"

# A model name with brackets
spawn df-five "$work/prompt.txt" --model "opus[1m]" >/dev/null 2>&1
check "a model name with brackets is accepted" test $? -eq 0

# A prompt path with a space and a quote
mkdir "$work/dir with 'q' and space"
printf '/orchestrator odd path prompt.\n' >"$work/dir with 'q' and space/p.txt"
spawn df-four "$work/dir with 'q' and space/p.txt" >/dev/null 2>&1
settle
check "an odd prompt path reaches claude intact" grep -q "odd path prompt" <<<"$(pane_of '=main:=df-four')"

# Refusals create nothing and leave the caller alone
before=$(windows)
refused() { # <label> <expected rc> <args...>
  local label=$1 want=$2
  shift 2
  spawn "$@" >/dev/null 2>&1
  local rc=$?
  check "$label" test "$rc" -eq "$want" -a "$(windows)" = "$before"
}
refused "an existing window name is refused" 2 df-one "$work/prompt.txt"
refused "an uppercase name is refused" 2 DF-x "$work/prompt.txt"
refused "a name without a hyphen is refused" 2 dfx "$work/prompt.txt"
refused "a name with a space is refused" 2 "df x" "$work/prompt.txt"
refused "a name with a colon is refused" 2 "df:x" "$work/prompt.txt"
refused "a name starting with a dash is refused" 2 -x "$work/prompt.txt"
refused "a missing prompt file is refused" 2 df-x "$work/none.txt"
refused "a relative prompt path is refused" 2 df-x prompt.txt
printf '\n\n' >"$work/empty.txt"
refused "a prompt file with no text is refused" 2 df-x "$work/empty.txt"
refused "a non-numeric budget is refused" 2 df-x "$work/prompt.txt" --budget lots
refused "a zero budget is refused" 2 df-x "$work/prompt.txt" --budget 0
refused "a model with a shell character is refused" 2 df-x "$work/prompt.txt" --model 'a;b'
refused "a model starting with a dash is refused" 2 df-x "$work/prompt.txt" --model -x
refused "--model without a value is refused" 2 df-x "$work/prompt.txt" --model
refused "an unknown flag is refused" 2 df-x "$work/prompt.txt" --yolo
refused "a missing prompt argument is refused" 2 df-x
refused "no arguments are refused" 2
nogit=$(mktemp -d)
(cd "$nogit" && TMUX=$(t display-message -p '#{socket_path},#{pid},0') TMUX_PANE=$caller "$skill/spawn-orchestrator.sh" df-x "$work/prompt.txt" >/dev/null 2>&1)
check "a spawn outside a git repository is refused and creates nothing" test $? -eq 2 -a "$(windows)" = "$before"
rm -rf "$nogit"
check "the caller still has its name after the refusals" test "$(t display-message -p -t "$caller" '#{window_name}')" = caller

# Outside tmux
(cd "$work" && env -u TMUX -u TMUX_PANE "$skill/spawn-orchestrator.sh" df-x "$work/prompt.txt" >/dev/null 2>&1)
check "outside tmux it exits 3 and creates nothing" test $? -eq 3 -a "$(windows)" = "$before"

# A failing tmux: exit 4, nothing created, the caller keeps its name
mkdir "$work/failbin"
real_tmux=$(command -v tmux)
# shellcheck disable=SC2016 # $1 is for the wrapper to expand
printf '#!/bin/sh\n[ "$1" = new-window ] && exit 1\nexec %s "$@"\n' "$real_tmux" >"$work/failbin/tmux"
chmod +x "$work/failbin/tmux"
(cd "$work" && TMUX=$(t display-message -p '#{socket_path},#{pid},0') TMUX_PANE=$caller PATH=$work/failbin:$work/bin:$PATH "$skill/spawn-orchestrator.sh" df-x "$work/prompt.txt" >/dev/null 2>&1)
check "a failed new-window exits 4 and creates nothing" test $? -eq 4 -a "$(windows)" = "$before"
check "the caller keeps its name after a failed spawn" test "$(t display-message -p -t "$caller" '#{window_name}')" = caller

# The overseer flags. The owner's client, a control client here, stays on its session through every start.
# A control client ends at the end of its input, so this shell holds the pipe open.
mkfifo "$work/client-input"
exec 7<>"$work/client-input"
t -C attach-session -t '=main' <&7 >/dev/null 2>&1 &
for _ in $(seq 1 20); do
  [[ -n $(t list-clients) ]] && break
  sleep 0.1
done
client_before=$(t list-clients -F '#{client_session} #{window_id}')
check "the owner's client is attached" test -n "$client_before"
sessions() { t list-sessions -F '#{session_name}' | sort | tr '\n' ' '; }
windows_in() { t list-windows -t "=$1" -F '#{window_name}' | sort | tr '\n' ' '; }

t new-session -d -s overseers-r-other -n other-win "sleep 300"
out=$(spawn ov-bar-1 "$work/prompt.txt" --into overseers-r --permission-mode auto --role overseer 2>&1)
check "a start into a new tmux session exits 0" test $? -eq 0
standin_ready '=overseers-r:=ov-bar-1'
check "a session whose name only starts the same is not used" test "$(windows_in overseers-r-other)" = "other-win "
check "--into makes the session with the one window" test "$(windows_in overseers-r)" = "ov-bar-1 "
check "it prints the command that switches the client" grep -qx "tmux switch-client -t overseers-r" <<<"$out"
pane=$(pane_of '=overseers-r:=ov-bar-1')
check "the window opens in the repo root" test "$(t display-message -p -t '=overseers-r:=ov-bar-1' '#{pane_current_path}')" = "$(realpath "$work")"
check "--permission-mode auto reaches claude" flag_has_value "$pane" --permission-mode auto
check "the role reaches claude's environment" grep -qx "standin role=overseer" <<<"$pane"
check "an overseer gets a 500000 budget" grep -q "standin budget=500000 args=5" <<<"$pane"

mkdir "$work/ov 'q' dir"
# shellcheck disable=SC2016 # the dollar sign is literal test text
printf '/orchestrator overseer odd $path "prompt".\n' >"$work/ov 'q' dir/p.txt"
spawn ov-bar-2 "$work/ov 'q' dir/p.txt" --role overseer --budget 424242 --model 'opus[1m]' --into overseers-r --permission-mode auto >/dev/null 2>&1
check "a start into the standing session exits 0" test $? -eq 0
standin_ready '=overseers-r:=ov-bar-2'
check "a second start adds a window to it" test "$(windows_in overseers-r)" = "ov-bar-1 ov-bar-2 "
pane=$(pane_of '=overseers-r:=ov-bar-2')
check "--budget replaces the overseer's default" grep -q "standin budget=424242 args=7" <<<"$pane"
check "the role stands beside the budget" grep -qx "standin role=overseer" <<<"$pane"
check "a bracketed model stands beside the mode" flag_has_value "$pane" --model 'opus\[1m\]'
# shellcheck disable=SC2016 # the dollar sign is literal test text
check "an odd prompt path reaches an overseer intact" grep -qF 'overseer odd $path "prompt".' <<<"$pane"
check "a new window in the session is not made active" test "$(t display-message -p -t '=overseers-r:=ov-bar-2' '#{window_active}')" = 0

spawn ov-solo-1 "$work/prompt.txt" --role overseer >/dev/null 2>&1
standin_ready '=main:=ov-solo-1'
pane=$(pane_of '=main:=ov-solo-1')
check "a role alone sets no permission mode" not grep -q -e --permission-mode <<<"$pane"
spawn df-mode "$work/prompt.txt" --permission-mode auto >/dev/null 2>&1
standin_ready '=main:=df-mode'
pane=$(pane_of '=main:=df-mode')
check "a mode alone sets no role" grep -qx "standin role=none" <<<"$pane"
check "a mode alone sets no budget" grep -q "standin budget=none args=5" <<<"$pane"

# The role and budget stay with claude and do not reach the shell that follows it.
printf '#!/bin/sh\necho quick ran\n' >"$work/bin/claude-quick"
chmod +x "$work/bin/claude-quick"
t set-option -g default-shell /bin/sh
t set-environment -g PS1 'shell ready>'
t new-session -d -s quick -n quick-win "sleep 300"
mv "$work/bin/claude" "$work/bin/claude-slow"
mv "$work/bin/claude-quick" "$work/bin/claude"
spawn ov-quick-1 "$work/prompt.txt" --into quick --role overseer >/dev/null 2>&1
pane_shows '=quick:=ov-quick-1' 'quick ran'
mv "$work/bin/claude-slow" "$work/bin/claude"
pane_shows '=quick:=ov-quick-1' 'shell ready>'
t set-option -gu default-shell
t set-environment -gu PS1
# shellcheck disable=SC2016 # the pane's shell expands it
t send-keys -t '=quick:=ov-quick-1' 'echo "after=[$CLAUDE_ORCH_ROLE$CLAUDE_CONTEXT_BUDGET]"' Enter
check "the shell after claude has no role" pane_shows '=quick:=ov-quick-1' 'after=[]'

# A plain start from an overseer's window: the role and the budget of the caller do not reach the new session.
overseer_pane=$(t display-message -p -t '=overseers-r:=ov-bar-1' '#{pane_id}')
spawn_as_overseer() { caller=$overseer_pane CLAUDE_ORCH_ROLE=overseer CLAUDE_CONTEXT_BUDGET=500000 spawn "$@" >/dev/null 2>&1; }
spawn_as_overseer df-child "$work/prompt.txt"
spawn_as_overseer df-child-into "$work/prompt.txt" --into child-s
for window in =overseers-r:=df-child =child-s:=df-child-into; do
  standin_ready "$window"
  pane=$(pane_of "$window")
  check "a plain start from an overseer passes no role to $window" grep -qx "standin role=none" <<<"$pane"
  check "a plain start from an overseer passes no budget to $window" grep -q "standin budget=none" <<<"$pane"
done

# The replacement command of the overseer's note, run as written in the overseer's window
mkdir "$work/note-state"
{
  printf '{"message":{"content":[{"type":"text","text":"Base directory for this skill: %s/.claude/skills/orchestrator\\n"}]}}\n' "$HOME"
  printf '{"message":{"usage":{"input_tokens":480000}}}\n'
} >"$work/note.jsonl"
command=$(jq -nc --arg t "$work/note.jsonl" '{transcript_path: $t, session_id: "n1"}' |
  env -u CLAUDE_CONTEXT_HANDOFF -u CLAUDE_CONTEXT_WIND_DOWN TMUX=x CLAUDE_ORCH_ROLE=overseer CLAUDE_CONTEXT_BUDGET=500000 CLAUDE_CONTEXT_STATE_DIR="$work/note-state" "$skill/../../hooks/context-budget.sh" |
  jq -r .hookSpecificOutput.additionalContext | grep -o 'spawn-orchestrator\.sh .*--budget [0-9]*')
command=${command/'ov-<area>-<n+1>'/ov-bar-3}
command=${command/'<prompt-file>'/"'$work/prompt.txt'"}
(cd "$work" && TMUX=$(t display-message -p '#{socket_path},#{pid},0') TMUX_PANE=$overseer_pane PATH=$work/bin:$PATH bash -c "'$skill'/$command" >/dev/null 2>&1)
check "the note's replacement command runs as written" test $? -eq 0
standin_ready '=overseers-r:=ov-bar-3'
check "it opens the replacement beside the overseer" grep -qw ov-bar-3 <<<"$(windows_in overseers-r)"
check "the replacement has the role" grep -qx "standin role=overseer" <<<"$(pane_of '=overseers-r:=ov-bar-3')"

# Two starts at the same moment. The slow has-session puts both past any check for the missing session.
mkdir "$work/slowbin"
real_tmux=$(command -v tmux)
# shellcheck disable=SC2016 # $1 is for the wrapper to expand
printf '#!/bin/sh\nif [ "$1" = has-session ]; then %s "$@"; rc=$?; sleep 1; exit $rc; fi\nexec %s "$@"\n' "$real_tmux" "$real_tmux" >"$work/slowbin/tmux"
chmod +x "$work/slowbin/tmux"
caller_tmux=$(t display-message -p '#{socket_path},#{pid},0')
start_slow() { (cd "$work" && TMUX=$caller_tmux TMUX_PANE=$caller PATH=$work/slowbin:$work/bin:$PATH exec "$skill/spawn-orchestrator.sh" "$1" "$work/prompt.txt" --into race --role overseer >/dev/null 2>&1); }
start_slow ov-race-1 &
first=$!
start_slow ov-race-2 &
second=$!
wait "$first"
first_rc=$?
wait "$second"
second_rc=$?
check "two starts at the same moment both exit 0" test "$first_rc $second_rc" = "0 0"
check "they share one session, one window each" test "$(windows_in race 2>/dev/null)" = "ov-race-1 ov-race-2 "

# The refusals of the overseer flags make no session and no window
before=$(windows)
sessions_before=$(sessions)
refused "a name in use in another tmux session is refused" 2 ov-bar-1 "$work/prompt.txt" --into elsewhere
refused "a name in use in the target session is refused" 2 ov-bar-1 "$work/prompt.txt" --into overseers-r
refused "a name in use elsewhere is refused without --into" 2 ov-bar-1 "$work/prompt.txt"
refused "a session name equal to the new window is refused" 2 ov-x-1 "$work/prompt.txt" --into ov-x-1
refused "a session name equal to another window is refused" 2 ov-x-1 "$work/prompt.txt" --into caller
refused "another permission mode is refused" 2 ov-x-1 "$work/prompt.txt" --into new-s --permission-mode bypassPermissions
refused "an empty permission mode is refused" 2 ov-x-1 "$work/prompt.txt" --into new-s --permission-mode ''
refused "--permission-mode without a value is refused" 2 ov-x-1 "$work/prompt.txt" --permission-mode
refused "another role is refused" 2 ov-x-1 "$work/prompt.txt" --into new-s --role planner
refused "a role with a shell character is refused" 2 ov-x-1 "$work/prompt.txt" --into new-s --role 'overseer;id'
refused "an empty role is refused" 2 ov-x-1 "$work/prompt.txt" --into new-s --role ''
refused "--role without a value is refused" 2 ov-x-1 "$work/prompt.txt" --role
refused "an overseer without the ov- prefix is refused" 2 df-x "$work/prompt.txt" --into new-s --role overseer
refused "an overseer name that only holds ov is refused" 2 ovx-1 "$work/prompt.txt" --into new-s --role overseer
refused "an empty session name is refused" 2 ov-x-1 "$work/prompt.txt" --into ''
refused "a session name with a colon is refused" 2 ov-x-1 "$work/prompt.txt" --into 'a:b'
refused "a session name with a dot is refused" 2 ov-x-1 "$work/prompt.txt" --into overseers-foo.js
refused "a session name with a slash is refused, as in watch.sh" 2 ov-x-1 "$work/prompt.txt" --into overseers-a/b
refused "a session name with a leading underscore is refused, as in watch.sh" 2 ov-x-1 "$work/prompt.txt" --into _x
refused "a session name starting with a dash is refused" 2 ov-x-1 "$work/prompt.txt" --into -a
refused "--into without a value is refused" 2 ov-x-1 "$work/prompt.txt" --into
check "the refusals made no tmux session" test "$(sessions)" = "$sessions_before"
check "the owner's client stayed where it was" test "$(t list-clients -F '#{client_session} #{window_id}')" = "$client_before"

# A tmux that can make neither session nor window: exit 4, nothing created
# shellcheck disable=SC2016 # $1 is for the wrapper to expand
printf '#!/bin/sh\ncase $1 in new-window | new-session) exit 1 ;; esac\nexec %s "$@"\n' "$real_tmux" >"$work/failbin/tmux"
out=$(cd "$work" && TMUX=$caller_tmux TMUX_PANE=$caller PATH=$work/failbin:$work/bin:$PATH "$skill/spawn-orchestrator.sh" ov-x-1 "$work/prompt.txt" --into new-s --role overseer 2>/dev/null)
rc=$?
check "a failed start into a session exits 4 and creates nothing" test "$rc" -eq 4 -a "$(sessions)$(windows)" = "$sessions_before$before"
check "and prints no switch command" test -z "$out"
# shellcheck disable=SC2016 # $1 is for the wrapper to expand
printf '#!/bin/sh\n[ "$1" = new-session ] && exit 1\nexec %s "$@"\n' "$real_tmux" >"$work/failbin/tmux"
(cd "$work" && TMUX=$caller_tmux TMUX_PANE=$caller PATH=$work/failbin:$work/bin:$PATH "$skill/spawn-orchestrator.sh" ov-x-1 "$work/prompt.txt" --into overseers-r-oth --role overseer >/dev/null 2>&1)
rc=$?
check "a failed new session does not open the window in a session with a longer name" test "$rc" -eq 4 -a "$(windows)" = "$before"

echo "$pass passed, $fail failed"
[[ $fail -eq 0 ]]
