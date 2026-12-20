#!/usr/bin/env bash
# Runs a tool in a floating pane. A tool that fails (no justfile, no plans) would close its pane before
# the error can be read, so on failure the pane waits for a key.
#   tool.sh [--name <title>] <command> [args...]
# This wrapper stays the pane's foreground process, so tmux would name the window "bash". --name re-runs the
# wrapper once with <title> as its argv0, which tmux's automatic-rename shows instead.
if [[ ${1:-} == --name ]]; then
    title=${2:?--name needs a title}
    shift 2
    exec -a "$title" bash "$0" "$@"
fi
"$@"
status=$?
if ((status != 0)); then
    printf '\n%s exited with status %d. Press any key to close.' "$1" "$status"
    read -rsn1
fi
