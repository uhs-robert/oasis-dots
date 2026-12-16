#!/usr/bin/env bash
# shellcheck disable=SC2154 # cwd, session, thinking and agent are assigned by the eval below
input=$(cat)

eval "$(printf '%s' "$input" | jq -r '
  @sh "cwd=\(.cwd // "")",
  @sh "session=\(.session_id // "")",
  @sh "name=\(.session_name // "")",
  @sh "agent=\(.agent.name // "")",
  @sh "model=\(.model.display_name // "")",
  @sh "effort=\(.effort.level // "")",
  @sh "thinking=\(.thinking.enabled // false)",
  @sh "transcript=\(.transcript_path // "")",
  @sh "window=\(.context_window.context_window_size // 1000000)",
  @sh "used=\(.context_window.current_usage // {} | (.input_tokens // 0) + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0))"')"

cfg="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
ttl=60

label=""
repo_root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)
if [ -n "$repo_root" ]; then
  branch=$(git -C "$repo_root" symbolic-ref --quiet --short HEAD 2>/dev/null)
  key=$(printf '%s@%s' "$repo_root" "$branch" | tr -c 'A-Za-z0-9._-' '_')
  cache="$cfg/.pr-cache/$key"
  mkdir -p "$cfg/.pr-cache"

  if [ -z "$(find "$cache" -newermt "-$ttl seconds" 2>/dev/null)" ]; then
    lock="$cache.lock"
    if mkdir "$lock" 2>/dev/null; then
      (
        bash "$cfg/pr-context.sh" "$repo_root" "$branch" "$cache"
        rmdir "$lock"
      ) >/dev/null 2>&1 &
      disown 2>/dev/null
    fi
  fi

  [ -f "$cache" ] && [ ! -L "$cache" ] && label=$(head -c 64 "$cache" | tr -d '\000-\037')

  # Branch number carries the issue while gh is still resolving, or when it cannot.
  if [ -z "$label" ]; then
    num=$(printf '%s' "$branch" | grep -oE '[0-9]{1,6}' | head -1)
    [ -n "$num" ] && label="#$num"
  fi
fi

# Caveman's mode file outlives the plugin, so only ask it for a badge while the plugin is enabled.
badge=""
if jq -e '.enabledPlugins["caveman@caveman"] == true' "$HOME/.claude/settings.json" >/dev/null 2>&1; then
  badge=$(printf '%s' "$input" | bash "$HOME/.claude/plugins/marketplaces/caveman/src/hooks/caveman-statusline.sh")
fi

# Context used against the model's window. The colour follows the owner's smaller working budget instead, turning at
# the context-budget hook's wind-down and handoff points, since a 1M window's percentage barely moves before them.
# Budget and points use the hook's formula and variables: keep them in step with hooks/context-budget.sh.
budget=${CLAUDE_CONTEXT_BUDGET:-300000}
state_dir=${CLAUDE_CONTEXT_STATE_DIR:-${XDG_RUNTIME_DIR:-/tmp}/claude-context-budget}
budget_file="$state_dir/$session.budget"
if [ -n "$session" ] && [ -f "$budget_file" ]; then
  file_budget=$(head -c 16 "$budget_file" 2>/dev/null)
  case $file_budget in '' | *[!0-9]*) ;; *) budget=$((10#$file_budget)) ;; esac
fi
[ "$budget" -gt 0 ] 2>/dev/null || budget=300000
handoff=${CLAUDE_CONTEXT_HANDOFF:-$((budget - 25000))}
wind_down=${CLAUDE_CONTEXT_WIND_DOWN:-$((handoff - 40000))}
if [ "${used:-0}" -eq 0 ] && [ -f "$transcript" ]; then
  # Older versions send no context_window: take the latest main-chain response's usage from the transcript.
  used=$(tac "$transcript" | grep -F '"usage"' | grep -v -F '"isSidechain":true' -m1 |
    jq '.message.usage | .input_tokens + (.cache_read_input_tokens // 0) + (.cache_creation_input_tokens // 0)' 2>/dev/null)
fi
context=""
if [ "${used:-0}" -gt 0 ] 2>/dev/null; then
  colour=114 level=green
  [ "$used" -ge "$wind_down" ] && colour=179 level=yellow
  [ "$used" -ge "$handoff" ] && colour=167 level=red
  if [ "$window" -ge 1000000 ]; then size="$((window / 1000000))M"; else size="$((window / 1000))k"; fi
  context=$(printf '\033[38;5;%sm%sk/%s %s%%\033[0m' "$colour" "$((used / 1000))" "$size" "$((used * 100 / window))")
fi

# Tab tag: the used tokens, a colour level and the session id on this pane's options, drawn by the tab format in
# .tmux.conf. A pane option, so two Claude panes in one window keep their own values. The id lets SessionEnd clear only
# its own session's tag. tmux redraws every client on any set, so one `if -F` writes only when a value changed. Never
# lets tmux fail or stall the footer: errors are dropped and timeout caps a stuck server.
if [ -n "${TMUX_PANE:-}" ] && command -v tmux >/dev/null 2>&1; then
  if [ "${used:-0}" -gt 0 ] 2>/dev/null; then
    if [ "$used" -ge 1000000 ]; then tag="$((used / 1000000))M"; else tag="$((used / 1000))K"; fi
    timeout 1 tmux if -F -t "$TMUX_PANE" \
      "#{&&:#{&&:#{==:#{@claude_ctx},$tag},#{==:#{@claude_ctx_level},$level}},#{==:#{@claude_ctx_sid},$session}}" '' \
      "set -p -t $TMUX_PANE @claude_ctx $tag ; set -p -t $TMUX_PANE @claude_ctx_level $level ; set -p -t $TMUX_PANE @claude_ctx_sid '$session'" \
      >/dev/null 2>&1
  else
    timeout 1 tmux if -F -t "$TMUX_PANE" '#{==:#{@claude_ctx},}' '' \
      "set -pu -t $TMUX_PANE @claude_ctx ; set -pu -t $TMUX_PANE @claude_ctx_level ; set -pu -t $TMUX_PANE @claude_ctx_sid" \
      >/dev/null 2>&1
  fi
fi

sep=" \033[38;5;240m·\033[0m "
printf '\033[38;5;250m%s\033[0m' "$(basename "$cwd")"
[ -n "$name" ] && printf "$sep"'\033[38;5;110m%s\033[0m' "$(printf '%s' "$name" | head -c 40)"
[ -n "$label" ] && printf "$sep"'\033[38;5;114m%s\033[0m' "$(printf '%s' "$label" | head -c 48)"
if [ -n "$model" ]; then
  printf '%b' "$sep"
  [ -n "$agent" ] && printf '\033[38;5;176m%s\033[0m ' "$(printf '%s' "$agent" | head -c 32)"
  printf '\033[38;5;245m%s' "$model"
  [ -n "$effort" ] && printf ' %s' "$effort"
  [ "$thinking" = "false" ] && printf ' no-think'
  printf '\033[0m'
fi
[ -n "$context" ] && printf "$sep"'%b' "$context"
[ -n "$badge" ] && printf ' %s' "$badge"
exit 0
