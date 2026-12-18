#!/usr/bin/env bash
# Enables the timer that tears down abandoned shadow bar runs (#2021).

# The systemd package is optional and ships the units, so this does nothing, silently, unless it was stowed.
# The unit's own path (~/dotfiles) is only a default: the drop-in points it at the checkout install.sh ran from.
setup_shadow_reap_timer() {
  [[ -e "$HOME/.config/systemd/user/shadow-reap.timer" ]] || return 0
  write_shadow_reap_dropin
  if systemctl --user show-environment &>/dev/null; then
    systemctl --user daemon-reload
    systemctl --user is-enabled shadow-reap.timer &>/dev/null || systemctl --user enable --now shadow-reap.timer
  else
    warn "User systemd not available, enable the shadow reap timer after login: systemctl --user enable --now shadow-reap.timer"
  fi
}

write_shadow_reap_dropin() {
  # systemd reads % as a specifier in both settings, so a literal one in the path is doubled.
  local script="$DOTFILES_DIR/.claude/skills/shadow/shadow.sh"
  script=${script//%/%%}
  local dropin_dir="$HOME/.config/systemd/user/shadow-reap.service.d"
  mkdir -p "$dropin_dir"
  printf '%s\n' '# Written by install.sh: the checkout this machine runs the shadow script from.' \
    '[Unit]' 'ConditionPathExists=' "ConditionPathExists=$script" \
    '[Service]' 'ExecStart=' "ExecStart=\"$script\" reap" >"$dropin_dir/checkout.conf"
}
