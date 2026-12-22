#!/usr/bin/env bash
# Gives each session a letter in its @tree_key option, which pick-tree (.tmux.conf) shows as the session's shortcut.
# Windows use their own index there, so sessions need keys that are not digits. A choose-tree shortcut overrides the
# tree-mode command on the same key, so the letters skip every key tree mode binds. The free home-row keys (a s d)
# come first. Sessions past the eleventh get no key.
set -euo pipefail

letters=asdeopuwyzb
i=0
# The session hooks run this in the background, so two runs can overlap. The lock covers the snapshot and every
# write, so an older run cannot hand out letters from a stale session list.
exec 9>"$(tmux display-message -p '#{socket_path}').tree-keys.lock"
flock 9
# choose-tree lists sessions by creation order, which is session id order.
# The background session is hidden from the session picker, so it must not use up a letter.
while read -r session_id; do
    tmux set-option -t "$session_id" @tree_key "${letters:i:1}"
    i=$((i + 1))
done < <(tmux list-sessions -f '#{!=:#{session_name},background}' -F '#{session_id}' | sort -t '$' -k 2 -n)
