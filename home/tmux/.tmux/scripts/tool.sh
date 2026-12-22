#!/usr/bin/env bash
# Runs a tool in a floating pane. A tool that fails (no justfile, no plans) would close its pane before
# the error can be read, so on failure the pane waits for a key.
#   tool.sh <command> [args...]
"$@"
status=$?
~/.tmux/scripts/background.sh ended "$status"
if ((status != 0)); then
    printf '\n%s exited with status %d. Press any key to close.' "$1" "$status"
    read -rsn1
fi
