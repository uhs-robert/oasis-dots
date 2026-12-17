#!/usr/bin/env bash
# PostToolUse and PostToolUseFailure(Bash): report conflict markers in the commits a command just made. Runs only where
# guard-masked-checks.sh left a note (one "<HEAD before>\t<repo>" line per commit step) because the command could have
# resolved the conflict itself. A failed command counts too: an earlier step in it may have committed.
set -u
input=$(cat)
id=$(jq -r '.tool_use_id // empty' <<<"$input")
[[ $id =~ ^[A-Za-z0-9_-]+$ ]] || exit 0
note=${CLAUDE_MARKER_CHECK_DIR:-${XDG_RUNTIME_DIR:-/tmp}/claude-marker-checks}/$id
[[ -f $note ]] || exit 0

marked=$(
  sort -u "$note" | while IFS=$'\t' read -r before top; do
    # -c lists only the files a merge commit changed against both parents, so files that came in from main do not count.
    git -C "$top" -c core.quotePath=false log --first-parent -c --name-only --format= "$before..HEAD" 2>/dev/null | sort -u |
      while IFS= read -r file; do
        [[ -n $file ]] || continue
        git -C "$top" show "HEAD:$file" 2>/dev/null | grep -qIE '^(<{7}|\|{7}|>{7})( |$)' && echo "$top/$file"
      done
  done | sort -u
)
rm -f "$note"
[[ -n $marked ]] || exit 0

reason="This command committed conflict markers in $(paste -sd ' ' <<<"$marked"). Resolve them and amend the commit now. If the command also pushed, push the fix too."
jq -n --arg r "$reason" --arg e "$(jq -r '.hook_event_name // "PostToolUse"' <<<"$input")" '{hookSpecificOutput: {hookEventName: $e, additionalContext: $r}}'
