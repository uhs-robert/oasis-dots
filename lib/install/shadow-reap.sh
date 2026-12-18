#!/usr/bin/env bash
# Enables the timer that tears down abandoned shadow bar runs (#2021).

# The systemd package is optional and ships the units, so this does nothing, silently, unless it was stowed.
setup_shadow_reap_timer() {
  [[ -e "$HOME/.config/systemd/user/shadow-reap.timer" ]] || return 0
  if systemctl --user show-environment &>/dev/null; then
    systemctl --user daemon-reload
    systemctl --user is-enabled shadow-reap.timer &>/dev/null || systemctl --user enable --now shadow-reap.timer
  else
    warn "User systemd not available, enable the shadow reap timer after login: systemctl --user enable --now shadow-reap.timer"
  fi
}
