#!/usr/bin/env bash
# Enables the packaged user timer that deletes old files from the agent temp folder.

# The agents package is optional and ships the rule, so this does nothing, silently, unless it was stowed. The timer is
# the one systemd ships, not a repo unit: it runs every user-tmpfiles.d rule, and uninstall.sh offers to disable it.
setup_agent_tmp_timer() {
  [[ -e "${XDG_CONFIG_HOME:-$HOME/.config}/user-tmpfiles.d/agent-tmp.conf" ]] || return 0
  if systemctl --user show-environment &>/dev/null; then
    systemctl --user is-enabled systemd-tmpfiles-clean.timer &>/dev/null || systemctl --user enable --now systemd-tmpfiles-clean.timer
  else
    warn "User systemd not available, enable the agent temp cleanup after login: systemctl --user enable --now systemd-tmpfiles-clean.timer"
  fi
}
