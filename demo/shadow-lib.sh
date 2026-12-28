#!/usr/bin/env bash
# Sourced by the demo scripts that shoot a shadow bar. The caller sets `repo` and `name`, and defines `die`.
# shellcheck disable=SC2154 # both come from the caller

shadow_sh=$repo/.claude/skills/shadow/shadow.sh

shadow() { "$shadow_sh" "$@"; }
ipc() { shadow ipc "$name" "$@" >/dev/null; }

set_style() {
  ipc style set "$1"
  sleep 1.5
  [[ $(shadow ipc "$name" style get) == "$1" ]] || die "style $1 did not apply"
}

open_popup() {
  ipc popup open "$1"
  shadow wait "$name" popup "$1" --timeout 10
  # The state IPC reports the frame drawn; charts and meters still ease in after it.
  sleep 1.2
}

close_popup() {
  ipc popup close
  shadow wait "$name" popup closed
}
