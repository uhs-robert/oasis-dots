#!/usr/bin/env bash
# Tests for context-budget.sh: an orchestrator session gets the size-check note once, then the handoff note once;
# other sessions, agents and a sidechain's usage are ignored.
set -u
# The checks assume the default budget, so overrides from the caller's shell must not reach the hook.
unset CLAUDE_CONTEXT_BUDGET CLAUDE_CONTEXT_WIND_DOWN CLAUDE_CONTEXT_HANDOFF CLAUDE_ORCH_ROLE
hook="$(dirname "$0")/../context-budget.sh"
failures=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

check() {
  local name=$1
  shift
  if "$@"; then echo "ok   $name"; else
    echo "FAIL $name"
    failures=$((failures + 1))
  fi
}

skill_line() {
  printf '{"type":"user","message":{"content":[{"type":"text","text":"Base directory for this skill: %s/.claude/skills/orchestrator\\n\\n# Orchestrator"}]}}\n' "$HOME"
}
usage_line() { # $1 tokens, $2 isSidechain
  printf '{"type":"assistant","isSidechain":%s,"message":{"usage":{"input_tokens":2,"cache_read_input_tokens":%d,"cache_creation_input_tokens":0}}}\n' "${2:-false}" "$1"
}
run_hook() { # $1 transcript, $2 session id, $3 extra input fields
  jq -nc --arg t "$1" --arg s "$2" "{transcript_path: \$t, session_id: \$s} ${3:-}" |
    TMUX=${test_tmux-/tmp/tmux-test/default,1,0} CLAUDE_CONTEXT_STATE_DIR="$tmp/state" bash "$hook"
}

t="$tmp/orch.jsonl"
{
  skill_line
  usage_line 200000
} >"$t"
check "below the threshold says nothing" test -z "$(run_hook "$t" s1)"

usage_line 240000 >>"$t"
out=$(run_hook "$t" s1)
check "at 235k the orchestrator gets the size check" grep -q 'Start only pieces' <<<"$out"
check "the size check bounds a piece by the handoff threshold" grep -q 'under 275k' <<<"$out"
check "the size check says to ask the owner for the next task" grep -q 'never end a turn idle' <<<"$out"
check "the note names the 300k budget" grep -q 'of 300k' <<<"$out"
check "the size check carries the cost table" grep -q '30-45k' <<<"$out"
check "the note is PostToolUse context" test "$(jq -r .hookSpecificOutput.hookEventName <<<"$out")" = PostToolUse
check "the wind-down note comes once" test -z "$(run_hook "$t" s1)"

usage_line 400000 true >>"$t"
check "a sidechain's usage is not the session's" test -z "$(run_hook "$t" s1)"

usage_line 265000 >>"$t"
usage_line 270000 >>"$t"
check "at 270k there is no handoff note yet" test -z "$(run_hook "$t" s1)"

usage_line 276000 >>"$t"
out=$(run_hook "$t" s1)
check "at 275k the orchestrator is told to hand off" grep -q 'Hand off now' <<<"$out"
check "the handoff note carries the spawn step" grep -q 'spawn-successor.sh' <<<"$out"
check "the handoff note gives the fixed line" grep -q 'Handing off at the context budget' <<<"$out"
check "the handoff note comes once" test -z "$(run_hook "$t" s1)"

h="$tmp/handoff.jsonl"
{
  printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"%s/.claude/skills/orchestrator/SKILL.md"}}]}}\n' "$HOME"
  usage_line 280000
} >"$h"
check "a successor that read the skill file counts as an orchestrator" grep -q 'Hand off now' <<<"$(run_hook "$h" s2)"

o="$tmp/other.jsonl"
{
  printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"grep \\"text\\":\\"Base directory for this skill: %s/.claude/skills/orchestrator\\\\n"}}]}}\n' "$HOME"
  usage_line 280000
} >"$o"
check "a session that only mentions the skill is left alone" test -z "$(run_hook "$o" s3)"
check "an agent inside an orchestrator is left alone" test -z "$(run_hook "$h" s4 '+ {agent_id: "a1"}')"
check "an orchestrator outside tmux is left alone" test -z "$(test_tmux='' run_hook "$h" s5)"

b="$tmp/budget.jsonl"
{
  skill_line
  usage_line 140000
} >"$b"
out=$(CLAUDE_CONTEXT_BUDGET=200000 run_hook "$b" s6)
check "a smaller budget moves the wind-down point to 40k before its handoff" grep -q 'under 175k' <<<"$out"
check "a smaller budget is the one the note names" grep -q 'of 200k' <<<"$out"
{
  skill_line
  usage_line 134000
} >"$b.low"
check "a smaller budget says nothing below its wind-down point" test -z "$(CLAUDE_CONTEXT_BUDGET=200000 run_hook "$b.low" s7)"

# The per-session budget file wins over the env var, and raising it re-arms the notes.
f="$tmp/file.jsonl"
{
  skill_line
  usage_line 276000
} >"$f"
echo 400000 >"$tmp/state/s8.budget"
check "a budget file beats the env var" test -z "$(CLAUDE_CONTEXT_BUDGET=300000 run_hook "$f" s8)"
echo 300000 >"$tmp/state/s9.budget"
check "a budget file sets the point the note names" grep -q 'of 300k' <<<"$(CLAUDE_CONTEXT_BUDGET=900000 run_hook "$f" s9)"
check "the handoff note had come once" test -z "$(run_hook "$f" s9)"
sleep 1
echo 350000 >"$tmp/state/s9.budget"
usage_line 330000 >>"$f"
check "a raised budget re-arms the notes" grep -q 'of 350k' <<<"$(run_hook "$f" s9)"
echo junk >"$tmp/state/s10.budget"
check "a malformed budget file falls back to the env var" grep -q 'of 200k' <<<"$(CLAUDE_CONTEXT_BUDGET=200000 run_hook "$b" s10)"
echo 080000 >"$tmp/state/s11.budget"
check "a budget file with a leading zero is read as decimal" grep -q 'of 80k' <<<"$(run_hook "$f" s11)"

plans=$(dirname "$(realpath "$0")")/../../../../plans/.local/bin/plans
# An overseer finishes its piece and replaces itself at the boundary. An orchestrator's notes hold none of that.
# shellcheck disable=SC2016 # the note's reader expands it
spawn_step='spawn-orchestrator.sh ov-<area>-<n+1> <prompt-file> --into "$(tmux display-message -p -t "$TMUX_PANE" '"'#S'"')" --permission-mode auto --role overseer --budget'
handoff_step='plans handoff --as <your session name> --to ov-<area>-<n+1> <id>...'
without() { ! grep -qF -- "$2" <<<"$1"; }
v="$tmp/overseer.jsonl"
{
  skill_line
  usage_line 440000
} >"$v"
run_overseer() { CLAUDE_ORCH_ROLE=overseer CLAUDE_CONTEXT_BUDGET=${2:-500000} run_hook "$v" "$1" | jq -r .hookSpecificOutput.additionalContext; }
out=$(run_overseer v1)
check "an overseer's wind-down note says to finish the piece" grep -q 'Finish the piece in flight and take no new piece' <<<"$out"
check "it carries the replacement, because a boundary can come before the second note" grep -qF -- "$spawn_step 500000" <<<"$out"
check "it does not offer small pieces" without "$out" 'Start only pieces'
check "it does not ask the owner" without "$out" AskUserQuestion
check "the overseer's wind-down note comes once" test -z "$(run_overseer v1)"
usage_line 480000 >>"$v"
wind_down_out=$out
out=$(run_overseer v1)
check "an overseer past the handoff point still finishes the piece" grep -q 'past the handoff point. Finish the piece' <<<"$out"
check "its handoff note carries the replacement" grep -qF -- "$spawn_step 500000" <<<"$out"
check "its handoff note hands the docs over" grep -qF -- "$handoff_step" <<<"$out"
check "its handoff note has no baton step" without "$out" spawn-successor.sh
check "the overseer's handoff note comes once" test -z "$(run_overseer v1)"
echo 450000 >"$tmp/state/v2.budget"
check "the replacement gets the budget the owner set" grep -qF -- "$spawn_step 450000" <<<"$(run_overseer v2)"

for note in "$wind_down_out" "$out"; do
  label=${note#*\. }
  label=${label%% *}
  check "note '$label': a piece held for a hand check counts as a boundary" grep -qF "or held for the owner's hand check" <<<"$note"
  check "note '$label': the docs are handed over before the replacement starts" grep -q 'plans handoff .*spawn-orchestrator\.sh' <<<"$note"
  # The note's handoff command as written, against the real plans: the queued and the held doc reach the replacement,
  # which claims them at once from another process, and the held doc keeps its wait.
  command=$(grep -o 'plans handoff .*<id>\.\.\.' <<<"$note")
  command=${command/<your session name>/ov-bar-1}
  command=${command/'ov-<area>-<n+1>'/ov-bar-2}
  command=${command/'<id>...'/piece-next piece-held}
  command=${command/#plans /}
  repo=$(mktemp -d -p "$tmp")
  git -C "$repo" init -q
  plans_here() { (cd "$repo" && env -u PLANS_SESSION -u CLAUDE_PID -u CLAUDE_CODE_SESSION_ID HOME="$tmp" "$plans" "$@"); }
  field() { sed -n "s/^$2: //p" "$repo/.plans/proj/$1.md"; }
  for id in piece-next piece-held; do
    plans_here new proj "$id" >/dev/null
    plans_here handoff --as df-orch --to ov-bar-1 "$id"
    plans_here claim "$id" --as ov-bar-1
  done
  plans_here set piece-held status=review waiting_on="owner: hand check the bar" >/dev/null
  read -ra handoff_args <<<"$command"
  plans_here "${handoff_args[@]}"
  check "note '$label': the handoff runs as written" test $? -eq 0
  for id in piece-next piece-held; do
    check "note '$label': $id goes to the replacement" test "$(field "$id" owner_session)" = ov-bar-2
    check "note '$label': $id stays with its orchestrator" test "$(field "$id" handed_by)" = df-orch
    check "note '$label': the replacement claims $id at once" plans_here claim "$id" --as ov-bar-2
  done
  check "note '$label': the held piece keeps its wait" grep -q 'hand check the bar' <<<"$(field piece-held waiting_on)"
done

for role in '' planner; do
  {
    skill_line
    usage_line 240000
  } >"$tmp/plain.jsonl"
  out=$(CLAUDE_ORCH_ROLE=$role run_hook "$tmp/plain.jsonl" "p1$role")
  check "role '$role': the wind-down note is the orchestrator's" grep -q 'Start only pieces' <<<"$out"
  check "role '$role': it names no replacement" without "$out" '--role overseer'
  usage_line 280000 >>"$tmp/plain.jsonl"
  out=$(CLAUDE_ORCH_ROLE=$role run_hook "$tmp/plain.jsonl" "p1$role")
  check "role '$role': the handoff note is the orchestrator's" grep -q 'spawn-successor.sh' <<<"$out"
  check "role '$role': it names no replacement either" without "$out" '--role overseer'
done
check "the overseer prompt loads the skill that the hook looks for" grep -q '^/orchestrator overseer\b' "$(dirname "$0")/../../skills/fleet/overseer-prompt.txt"

((failures == 0)) && echo "all passed" || exit 1
