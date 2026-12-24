#!/usr/bin/env bash
# System-level setup: files copied into /, the default shell, keyd, power-profiles-daemon and root's symlinks.

# shellcheck source=lib/common/system-files.sh
source "$(dirname "${BASH_SOURCE[0]:-$0}")/../common/system-files.sh"

# Prints the first profile copy of bigicons.uc.js (under either root) and returns 0, or returns 1 when no profile has one.
# -e follows symlinks, so a chrome folder linked into a private repo counts. The profile copy is only the source the owner edits:
# mozilla.cfg runs the root-owned copy in chrome.d that install_system_files makes from it.
firefox_bigicons_source() {
  local script
  # Both roots Firefox uses: ~/.config/mozilla/firefox (XDG, newer builds) and ~/.mozilla/firefox.
  for script in "$HOME"/.config/mozilla/firefox/*/chrome/bigicons.uc.js "$HOME"/.mozilla/firefox/*/chrome/bigicons.uc.js; do
    if [[ -e $script ]]; then
      printf '%s\n' "$script"
      return 0
    fi
  done
  return 1
}

# Whether the installed copy of system/$1 is missing or has other content. Run in $DOTFILES_DIR.
system_file_differs() { ! cmp -s "system/$1" "/$1"; }

# Makes a running keyd read its changed config. Never fails, so a keyd problem does not stop the install, and never starts a stopped keyd.
reload_keyd() {
  if ! command -v keyd >/dev/null || ! systemctl is-active --quiet keyd; then return 0; fi
  # With no file argument, keyd checks all of /etc/keyd, the same set that a reload reads. A config with errors can leave the keyboard unusable.
  if ! sudo keyd check; then
    warn "keyd config has errors, not reloaded (fix /etc/keyd, then run: sudo keyd reload)"
    return 0
  fi
  sudo keyd reload || warn "keyd reload failed, run: sudo keyd reload"
}

# Runs the reload that a word in the SYSTEM_FILES reload column stands for.
run_system_reload() {
  case $1 in
  udev)
    # A changed rule reaches the existing /dev/uinput node only once udev reloads its rules and replays the node's add event. No trigger
    # on input devices: it can disturb the live keyboard.
    # A caller that tests the status turns off set -e in here, so a failure must leave on its own.
    sudo udevadm control --reload || return
    # The trigger fails on the node of a module that is not loaded. modprobe fails when a kernel upgrade removed the running
    # kernel's modules, even with uinput already loaded, so only the trigger tells whether a reboot is needed.
    if sudo modprobe uinput 2>/dev/null; then
      sudo udevadm trigger --name-match=uinput
    elif ! sudo udevadm trigger --name-match=uinput 2>/dev/null; then
      warn "Could not load the uinput module, reboot to update access to /dev/uinput"
    fi
    ;;
  # A running user@.service takes a changed CPUWeight on daemon-reload.
  systemd) sudo systemctl daemon-reload ;;
  keyd) reload_keyd ;;
  *) return 1 ;;
  esac
}

install_system_files() {
  info "Installing system config files..."
  cd "$DOTFILES_DIR" || return 1
  local rows paths path mode reload keyd_changed=0
  # A table without these rows is as wrong as one that fails its check.
  if ! rows=$(system_files install system) || [[ -z $rows ]]; then die "lib/common/system-files.sh is not valid"; fi
  mapfile -t paths <<<"$rows"
  for path in "${paths[@]}"; do
    mode=$(system_file_field "$path" mode) || return 1
    reload=$(system_file_field "$path" reload) || return 1
    # Compared before the copy makes the two equal.
    if [[ $reload == keyd ]] && system_file_differs "$path"; then keyd_changed=1; fi
    sudo install -Dm"$mode" "system/$path" "/$path"
  done
  run_system_reload udev
  info "The JMTek USB audio rule applies after you replug the adapter or reboot"
  run_system_reload systemd
  if [[ $keyd_changed -eq 1 ]]; then run_system_reload keyd; fi
  # Firefox autoconfig: the package owns neither path (pacman -Qo), so upgrades leave them alone and no pacman hook is needed.
  # It is a root-level chrome-code hook, so it goes in only for a user who has the script it loads, and the script is a root-owned
  # copy in chrome.d beside mozilla.cfg: the profile is user-writable, so loading from it would turn any user file write into chrome code.
  # chrome.d is root, 0755 and made here whenever the autoconfig goes in: for a profile script or for the DesertFox browser module
  # (its install script is in the local checkout). The script goes in first, then mozilla.cfg: autoconfig.js names it, and
  # Firefox refuses to start when that file is missing.
  local bigicons_source=""
  if [[ -d /usr/lib/firefox ]] && { bigicons_source=$(firefox_bigicons_source) || desertfox_module_script >/dev/null; }; then
    sudo install -d -o root -g root -m755 /usr/lib/firefox/chrome.d
    if [[ -n $bigicons_source ]]; then
      sudo install -Dm644 "$bigicons_source" /usr/lib/firefox/chrome.d/bigicons.uc.js
    elif [[ -f /usr/lib/firefox/chrome.d/bigicons.uc.js ]]; then
      sudo rm -f /usr/lib/firefox/chrome.d/bigicons.uc.js && info "Removed the stale /usr/lib/firefox/chrome.d/bigicons.uc.js"
    fi
    sudo install -Dm644 system/usr/lib/firefox/mozilla.cfg /usr/lib/firefox/mozilla.cfg
    sudo install -Dm644 system/usr/lib/firefox/defaults/pref/autoconfig.js /usr/lib/firefox/defaults/pref/autoconfig.js
  else
    info "No Firefox profile has chrome/bigicons.uc.js and no DesertFox browser module, skipping the Firefox autoconfig"
    # A copy from an earlier run would keep running after its profile source went away. Only the script goes: mozilla.cfg loads
    # whatever chrome.d holds without an error when it is empty, and autoconfig.js plus mozilla.cfg stay as a pair, the way
    # uninstall.sh keeps the cfg.
    if [[ -f /usr/lib/firefox/chrome.d/bigicons.uc.js ]]; then
      sudo rm -f /usr/lib/firefox/chrome.d/bigicons.uc.js && info "Removed the stale /usr/lib/firefox/chrome.d/bigicons.uc.js"
    fi
  fi
  # The copy that older installs put beside mozilla.cfg is no longer loaded, so it only misleads.
  if [[ -f /usr/lib/firefox/bigicons.uc.js ]]; then
    sudo rm -f /usr/lib/firefox/bigicons.uc.js && info "Removed the old /usr/lib/firefox/bigicons.uc.js"
  fi
  success "System config files installed"
}

# Where system/$1 is installed. The tests redefine it to point at a scratch tree.
system_file_destination() { printf '/%s\n' "$1"; }

# Whether the installed copy of system/$1 is a regular file with the same content, mode $2 and owner root:root. Run in $DOTFILES_DIR.
installed_copy_matches() {
  local destination
  destination=$(system_file_destination "$1")
  [[ -f $destination && ! -L $destination ]] && cmp -s "system/$1" "$destination" && [[ $(stat -c '%a %u:%g' "$destination" 2>/dev/null) == "$2 0:0" ]]
}

# Prints the paths whose installed copy differs from system/, and on stderr the refresh rows that are not installed. Run in $DOTFILES_DIR.
pending_system_files() {
  local word rows paths path mode destination
  for word in copy refresh; do
    rows=$(system_files apply "$word") || return 1
    if [[ -z $rows ]]; then
      echo "system-files: no row with apply=$word" >&2
      return 1
    fi
    mapfile -t paths <<<"$rows"
    for path in "${paths[@]}"; do
      mode=$(system_file_field "$path" mode) || return 1
      destination=$(system_file_destination "$path")
      if [[ $word == refresh && ! -e $destination && ! -L $destination ]]; then
        warn "$destination is not installed here, skipping" >&2
      elif ! installed_copy_matches "$path" "$mode"; then
        printf '%s\n' "$path"
      fi
    done
  done
}

# Prints the rows that system-apply never copies, by the command that installs them.
print_skipped_system_files() {
  local rows paths path installer installer_command
  local -A skipped=()
  rows=$(system_files apply skip) || return 1
  mapfile -t paths <<<"$rows"
  for path in "${paths[@]}"; do
    installer=$(system_file_field "$path" install) || return 1
    if [[ $installer == none ]]; then
      installer_command='nothing (an editor file)'
    else
      installer_command=$(system_installer_command "$installer") || return 1
    fi
    skipped[$installer_command]+=" /$path"
  done
  echo 'Skipped, installed by:'
  for installer_command in "${!skipped[@]}"; do printf '  %s:%s\n' "$installer_command" "${skipped[$installer_command]}"; done | LC_ALL=C sort
}

# Prints what apply_system_files would copy, without sudo.
diff_system_files() {
  cd "$DOTFILES_DIR" || return 1
  local pending paths path
  pending=$(pending_system_files) || die "lib/common/system-files.sh is not valid"
  if [[ -n $pending ]]; then
    mapfile -t paths <<<"$pending"
    for path in "${paths[@]}"; do echo "differs: $(system_file_destination "$path")"; done
  else
    success "Nothing to copy"
  fi
  print_skipped_system_files
}

# Copies the files that differ, then runs every reload, so a rerun repairs one that an earlier run did not reach. A failed reload does
# not stop the others, but fails the run at the end.
apply_system_files() {
  cd "$DOTFILES_DIR" || return 1
  local pending paths=() path mode destination word failed_reload=0
  pending=$(pending_system_files) || die "lib/common/system-files.sh is not valid"
  if [[ -n $pending ]]; then mapfile -t paths <<<"$pending"; fi
  for path in "${paths[@]}"; do
    mode=$(system_file_field "$path" mode) || return 1
    destination=$(system_file_destination "$path")
    # Without -T, install enters a destination that is a directory or a link to one.
    sudo install -Dm"$mode" -T "system/$path" "$destination" || die "$destination was not copied, so no reload ran"
    success "Copied $destination"
  done
  for word in udev systemd keyd; do
    run_system_reload "$word" || {
      warn "The $word reload failed, rerun just system-apply"
      failed_reload=1
    }
  done
  print_skipped_system_files || return 1
  return "$failed_reload"
}

set_default_shell() {
  local zsh_path
  zsh_path="$(which zsh)"
  if [[ "$SHELL" == "$zsh_path" ]]; then
    warn "zsh already default shell, skipping"
    return
  fi
  info "Setting default shell to zsh..."
  sudo usermod -s "$zsh_path" "$USER"
  success "Default shell set to zsh (takes effect on next login)"
}

enable_keyd() {
  if ! command -v keyd &>/dev/null; then
    warn "keyd not installed, skipping"
    return
  fi
  if systemctl is-enabled keyd &>/dev/null; then
    warn "keyd already enabled, skipping"
    return
  fi
  info "Enabling keyd..."
  sudo systemctl enable --now keyd
  success "keyd enabled"
}

enable_power_profiles() {
  if ! command -v powerprofilesctl &>/dev/null; then
    warn "power-profiles-daemon not installed, skipping"
    return
  fi
  if systemctl is-enabled power-profiles-daemon &>/dev/null; then
    warn "power-profiles-daemon already enabled, skipping"
    return
  fi
  info "Enabling power-profiles-daemon..."
  sudo systemctl enable --now power-profiles-daemon
  success "power-profiles-daemon enabled"
}

setup_root_symlinks() {
  confirm "Link root's shell and Yazi config to your user config (uses sudo)?" || return 0
  info "Setting up root symlinks..."
  sudo mkdir -p /root/.config/yazi

  sudo ln -sfn "$HOME/.zshrc" /root/.zshrc
  sudo ln -sfn "$HOME/.zsh_plugins.txt" /root/.zsh_plugins.txt
  sudo ln -sfn "$HOME/.config/nvim" /root/.config/nvim

  for item in flavors plugins yazi.toml; do
    sudo ln -sfn "$HOME/.config/yazi/$item" "/root/.config/yazi/$item"
  done

  # Launcher that keeps root's Yazi keymap in sync with the user's, plus a shim
  # on sudo's secure_path so plain "sudo yazi" syncs too.
  sudo install -Dm755 "$DOTFILES_DIR/system/usr/local/bin/yazi-root" /usr/local/bin/yazi-root
  sudo install -Dm755 "$DOTFILES_DIR/system/usr/local/sbin/yazi" /usr/local/sbin/yazi

  if [[ -f "$HOME/.config/yazi/keymap.toml" ]]; then
    /usr/local/bin/yazi-root --sync-only
    success "Generated root Yazi keymap (rerun 'just sync-root-yazi' or launch 'yazi-root' to refresh)"
  else
    warn "Yazi keymap not found, skipping root keymap generation"
  fi

  sudo tee /root/.config/yazi/theme.toml >/dev/null <<'EOF'
[flavor]
dark = "oasis-sol-dark"
EOF

  success "Root symlinks set"
}
