#!/usr/bin/env bash
# SessionEnd: remove this session's context tag from its tmux pane (set by statusline-command.sh). Only the session
# that set the tag clears it: a `claude -p` started from the same pane has another id and leaves the parent's tag.
# Silent and always exit 0: a failure here must never disturb a session.
[[ -n ${TMUX_PANE:-} ]] || exit 0
session=$(jq -r '.session_id // empty' 2>/dev/null)
[[ $session =~ ^[A-Za-z0-9-]+$ ]] || exit 0
timeout 1 tmux if -F -t "$TMUX_PANE" "#{==:#{@claude_ctx_sid},$session}" \
  "set -pu -t $TMUX_PANE @claude_ctx ; set -pu -t $TMUX_PANE @claude_ctx_level ; set -pu -t $TMUX_PANE @claude_ctx_sid" \
  >/dev/null 2>&1
exit 0
