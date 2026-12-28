#!/usr/bin/env bash
# Enables the timer that saves the tmux sessions every 5 minutes (#2095).

# The systemd package is optional and ships the units, so this does nothing, silently, unless it was stowed.
setup_tmux_save_timer() {
  [[ -e "$HOME/.config/systemd/user/tmux-save.timer" ]] || return 0
  if systemctl --user show-environment &>/dev/null; then
    systemctl --user daemon-reload
    systemctl --user is-enabled tmux-save.timer &>/dev/null || systemctl --user enable --now tmux-save.timer
  else
    warn "User systemd not available, enable the tmux save timer after login: systemctl --user enable --now tmux-save.timer"
  fi
}
