#!/usr/bin/env bash
# PostToolUse: tell an orchestrator session when its context nears the owner's budget (CLAUDE_CONTEXT_BUDGET, 300k),
# so it winds down and hands off before quality drops. The model has a 1M window, so nothing stops it at the budget;
# this note is the only signal.
# Two notes, each sent once per session: at the wind-down point (size check: only small pieces from here), and at the
# handoff point (hand off now). Both sit a fixed distance below the budget, not a fraction of it, because the work
# they make room for has a fixed size: the handoff point leaves 25k for the handoff itself (~20k), which keeps
# forwarding its agents' reports until the last piece moves, and the wind-down point 40k more, so one in-flight PR
# cycle (30-45k) can finish. CLAUDE_CONTEXT_WIND_DOWN and CLAUDE_CONTEXT_HANDOFF override either point. The handoff note carries the steps so the
# session need not load the orchestrator-handoff skill just to start; the sizes in the first note are rough
# measurements of orchestrator context per kind of piece.
# The owner can state a different budget in chat: the orchestrator writes the number to <state dir>/<session id>.budget,
# which wins over CLAUDE_CONTEXT_BUDGET because the env var cannot change mid-session. Its session id is
# $CLAUDE_CODE_SESSION_ID in the Bash tool, the same id the hook gets as session_id.
# An overseer (CLAUDE_ORCH_ROLE=overseer, set by spawn-orchestrator.sh --role) hands off only between pieces, because a
# baton in the middle of a piece costs more than an overrun. Both of its notes carry the replacement steps: a session
# that reaches a piece boundary after the first note takes no new piece, so its context can stay below the second point.
# Other sessions and agents are left alone: only a session that loaded the orchestrator skill gets the notes.
# Outside tmux there is nowhere to open the successor, so the session gets no notes and its context keeps growing.
set -u
input=$(cat)
[[ -n ${TMUX:-} ]] || exit 0
[[ -z $(jq -r '.agent_id // empty' <<<"$input") ]] || exit 0
transcript=$(jq -r '.transcript_path // empty' <<<"$input")
session=$(jq -r '.session_id // empty' <<<"$input")
[[ -f $transcript && $session =~ ^[A-Za-z0-9-]+$ ]] || exit 0

state_dir=${CLAUDE_CONTEXT_STATE_DIR:-${XDG_RUNTIME_DIR:-/tmp}/claude-context-budget}
mkdir -p "$state_dir"
budget=${CLAUDE_CONTEXT_BUDGET:-300000}
budget_file="$state_dir/$session.budget"
if [[ -f $budget_file ]]; then
  file_budget=$(<"$budget_file")
  [[ $file_budget =~ ^[0-9]+$ ]] && budget=$((10#$file_budget))
fi
handoff=${CLAUDE_CONTEXT_HANDOFF:-$((budget - 25000))}
wind_down=${CLAUDE_CONTEXT_WIND_DOWN:-$((handoff - 40000))}
state="$state_dir/$session"
stage=$(cat "$state" 2>/dev/null || echo unknown)
# A budget file newer than the stage means the owner changed the budget since the stage was set, so the notes are due again.
if [[ $stage != unknown && $budget_file -nt $state ]]; then
  stage=0
  echo 0 >"$state"
fi

if [[ $stage == unknown ]]; then
  # The skill arrives either through /orchestrator (a text block starting with this line) or, on a handoff, through
  # a Read of its file. Both patterns include their JSON key, so a command that merely mentions them (its quotes
  # escaped inside a string) does not match. A grep of the whole transcript is cheap next to a tool call, and runs
  # only until the session is recognised.
  skill_dir="$HOME/.claude/skills/orchestrator"
  grep -q -F -e "\"text\":\"Base directory for this skill: $skill_dir\\n" -e "\"file_path\":\"$skill_dir/SKILL.md\"" "$transcript" || exit 0
  stage=0
  echo 0 >"$state"
fi
((stage >= 2)) && exit 0

# The latest main-chain response's usage is the context it was sent with.
used=$(tac "$transcript" | grep -F '"usage"' | grep -v -F '"isSidechain":true' -m1 |
  jq '.message.usage | .input_tokens + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0)' 2>/dev/null)
[[ $used =~ ^[0-9]+$ ]] || exit 0

if [[ ${CLAUDE_ORCH_ROLE:-} == overseer ]]; then
  # The handoff comes before the spawn, so the replacement can claim at once. A handed doc names no process, so plans
  # does not free it while the new session starts.
  at_boundary="At the piece boundary (every piece you took is merged with its doc closed, or held for the owner's hand check, and nothing is in flight), replace yourself. Write <main checkout>/.logs/<project>/overseer-<area>.md (area, owned files, conventions learned, last piece, queue order, held pieces) and update overseers.md beside it. Fill ~/.claude/skills/fleet/overseer-prompt.txt into a prompt file. If you still own docs, held ones included, run plans handoff --as <your session name> --to ov-<area>-<n+1> <id>... for all of them. Leave waiting_on as it is: the replacement merges a held piece after the owner's test. Then run ~/.claude/skills/orchestrator-handoff/spawn-orchestrator.sh ov-<area>-<n+1> <prompt-file> --into \"\$(tmux display-message -p -t \"\$TMUX_PANE\" '#S')\" --permission-mode auto --role overseer --budget $budget and, if it is refused, fix the cause and run it again under the same name. After it opened the window, run ~/.claude/skills/orchestrator-handoff/rename-window.sh done <your session name> and stop. Send no message and no baton."
  wind_down_note="Finish the piece in flight and take no new piece. Set up no replacement before the boundary. $at_boundary"
  handoff_note="You are past the handoff point. Finish the piece in flight all the same, and take no new piece. $at_boundary"
else
  wind_down_note="Start only pieces under ~10k of orchestrator context that keep you under $((handoff / 1000))k, and no new PR cycle (30-45k; a fix round, owner-test prep or a question is 3-8k; the handoff ~20k). With none left, ask the owner (AskUserQuestion) which open item to do next and offer to hand it to a fresh session; never end a turn idle. At $((handoff / 1000))k you will be told to hand off."
  handoff_note="Hand off now, via ~/.claude/skills/orchestrator-handoff/spawn-successor.sh <your session name>; write the line 'Handing off at the context budget.' first, end the turn, and on READY follow the skill's Hand over from step 1."
fi

note=''
if ((used >= handoff)); then
  note=$handoff_note
  echo 2 >"$state"
elif ((used >= wind_down && stage < 1)); then
  note=$wind_down_note
  echo 1 >"$state"
fi
[[ -n $note ]] || exit 0
jq -n --arg n "Context budget: $((used / 1000))k of $((budget / 1000))k. $note" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $n}}'
