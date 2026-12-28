#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$DOTFILES_DIR/lib/install/load.sh"

OPT_SYSTEM_FILES=1
OPT_SERVICES=1
OPT_YES=0

# User units the installer or the owner enables. disable_services runs before the unstow so each unit is still found
# and its wants link is removed. systemd-tmpfiles-clean.timer is the packaged one that cleans the agent temp folder. It also
# runs the owner's other user-tmpfiles.d rules, so the prompt names it like the rest and a "no" keeps it. tests/uninstall-order.sh checks this list against every stowed unit with an [Install] section.
USER_UNITS_TO_DISABLE=(voxtype voxtype-duck voxcmd-wake plans-serve calendar-sync.timer plans-backup.timer shadow-reap.timer tmux-save.timer systemd-tmpfiles-clean.timer)

# Set by main after disable_services: remove_system_files keeps the greeter files while greetd is still enabled.
GREETD_ENABLED=0

usage() {
  cat <<EOF
Usage: uninstall.sh [OPTIONS]

Removes the Oasis dotfiles installation. Unstows all packages (removes symlinks
from ~), optionally removes installed system files, disables services, and
reverts the default shell. Does not remove system packages or Cargo/Rust
as those should be removed manually.

Options:
  --no-system-files    Skip removal of system files (/etc/greetd, etc.)
  --no-services        Skip disabling services (greetd, keyd, sshd, voxtype, calendar timer, ...)
  -y, --yes            Auto-confirm all prompts
  -h, --help           Show this help message
EOF
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --no-system-files) OPT_SYSTEM_FILES=0 ;;
    --no-services) OPT_SERVICES=0 ;;
    -y | --yes) OPT_YES=1 ;;
    *) die "Unknown flag: $1" ;;
    esac
    shift
  done
}

# Runs stow -D on every package in stow.ini (CORE + OPTIONAL), removing their symlinks from ~.
unstow_packages() {
  info "Unstowing packages..."
  cd "$DOTFILES_DIR"
  mapfile -t all_pkgs < <(
    read_ini_section stow.ini CORE
    read_ini_section stow.ini OPTIONAL
  )
  for pkg in "${all_pkgs[@]}"; do
    if [[ ! -d "home/$pkg" ]]; then
      continue
    fi
    if stow -D "$pkg" 2>/dev/null; then
      # The agent shims are written by agent-shims, not stowed, so stow -D leaves them behind.
      [[ "$pkg" == agents ]] && home/agents/.local/bin/agent-shims --remove
      success "Unstowed $pkg"
    else
      warn "Could not unstow $pkg, may not have been stowed"
    fi
  done
}

# Prompts to remove the links made by clone_repos and install_nvim_config; the clones in repos/ stay.
remove_repo_links() {
  confirm "Remove repo links (~/.local/share/dotfiles/repos, ~/.config/nvim, keeptabs in ~/.local)?" || return 0

  if [[ -f "$REPOS_DIR/keeptabs/Makefile" ]] && make -s -C "$REPOS_DIR/keeptabs" uninstall; then
    success "Removed keeptabs from ~/.local"
  fi

  local nvim="$HOME/.config/nvim" repos
  repos="$(readlink -f "$REPOS_DIR" 2>/dev/null || true)"
  if [[ -L "$nvim" && -n "$repos" && "$(readlink -f "$nvim" 2>/dev/null)" == "$repos"/* ]]; then
    rm -f "$nvim" && success "Removed $nvim"
  else
    warn "$nvim is not a link into repos/, skipping"
  fi

  if [[ -L "$REPOS_LINK" ]]; then
    rm -f "$REPOS_LINK" && success "Removed $REPOS_LINK"
    rmdir "$(dirname "$REPOS_LINK")" 2>/dev/null || true
  fi
}

# Fills the array named $1 with the installed paths of the SYSTEM_FILES rows whose uninstall word is $2, and dies when the table
# cannot be read. An empty list is also an error: every word this script asks for has rows.
read_uninstall_paths() {
  local -n _installed_paths=$1
  local rows
  rows=$(system_files uninstall "$2") || die "lib/common/system-files.sh is not valid"
  [[ -n $rows ]] || die "lib/common/system-files.sh has no uninstall=$2 row"
  mapfile -t _installed_paths <<<"$rows"
  _installed_paths=("${_installed_paths[@]/#//}")
}

# Prompts to remove system files installed by install_system_files/install_greetd, in the order of the SYSTEM_FILES rows.
# The literal paths here are the ones that have no tracked file under system/.
remove_system_files() {
  [[ $OPT_SYSTEM_FILES -eq 0 ]] && return
  local greeter_files system_files_to_remove
  read_uninstall_paths greeter_files greeter
  read_uninstall_paths system_files_to_remove system
  confirm "Remove installed system files (/etc/greetd, /var/lib/qs-greeter, /etc/tuigreet, /etc/vtrgb-oasis, /etc/keyd, pacman hooks, the Tailscale-only sshd config, etc.)?" || return 0

  greeter_files+=(/etc/greetd/monitors.lua /etc/greetd/admin_user /var/log/qs-greeter.log)
  local greeter_dirs=(/etc/greetd/quickshell /var/lib/qs-greeter)
  local files=()
  # Removing config.toml under a greetd that stays enabled leaves a login screen that cannot start.
  if [[ ${GREETD_ENABLED:-0} -eq 1 ]]; then
    warn "greetd is still enabled: keeping its config and the greeter files (disable greetd, then rerun to remove them)"
  else
    files+=("${greeter_files[@]}")
  fi
  files+=("${system_files_to_remove[@]}" /usr/lib/firefox/bigicons.uc.js)
  for f in "${files[@]}"; do
    # autoconfig.js names mozilla.cfg, and Firefox refuses to start when that file is missing, so keep the cfg while the pref stays.
    if [[ $f == /usr/lib/firefox/mozilla.cfg && -f /usr/lib/firefox/defaults/pref/autoconfig.js ]]; then
      warn "$f kept: autoconfig.js is still installed"
    elif [[ -f "$f" ]]; then
      sudo rm -f "$f" && success "Removed $f"
    else
      warn "$f not found, skipping"
    fi
  done
  # The module's own script removes its files first, while chrome.d still exists; it refuses a chrome.d it cannot trust.
  if [[ -d /usr/lib/firefox/chrome.d ]]; then uninstall_desertfox_browser_module || warn "DesertFox browser module not removed by its script; chrome.d is removed below"; fi
  # chrome.d holds the bigicons copy and any drop-in another installer added: it goes whole. rm -rf on a symlink removes only the link.
  if [[ -e /usr/lib/firefox/chrome.d || -L /usr/lib/firefox/chrome.d ]]; then
    sudo rm -rf -- /usr/lib/firefox/chrome.d && success "Removed /usr/lib/firefox/chrome.d"
  else
    warn "/usr/lib/firefox/chrome.d not found, skipping"
  fi
  # The removed uinput rule stays loaded in udev, and its ACL stays on /dev/uinput, until udev reloads and replays the
  # node's add event (the mirror of install_system_files).
  run_system_reload udev
  # The removed drop-in keeps its weight on the user manager until systemd reloads (the mirror of install_system_files).
  sudo rmdir /etc/systemd/system/user@.service.d 2>/dev/null || true
  run_system_reload systemd
  # One rmdir: the Firefox extension file the voxcmd install put there is not ours to delete, so a used folder stays.
  sudo rmdir /usr/share/oasis-dots 2>/dev/null || true
  if [[ ${GREETD_ENABLED:-0} -eq 0 && -f /etc/greetd/hyprland.lua.bak ]]; then
    sudo mv /etc/greetd/hyprland.lua.bak /etc/greetd/hyprland.lua && success "Restored /etc/greetd/hyprland.lua from its pre-install backup"
  fi

  local dirs=()
  if [[ ${GREETD_ENABLED:-0} -eq 0 ]]; then dirs+=("${greeter_dirs[@]}"); fi
  for d in "${dirs[@]}"; do
    if [[ -d "$d" ]]; then
      sudo rm -rf "$d" && success "Removed $d"
    else
      warn "$d not found, skipping"
    fi
  done
}

# Prompts to remove the /root symlinks and generated files created by setup_root_symlinks.
# /root is mode 700, so runs under sudo rather than as the invoking user.
remove_root_symlinks() {
  [[ $OPT_SYSTEM_FILES -eq 0 ]] && return
  local installed_root_files
  read_uninstall_paths installed_root_files root
  confirm "Remove root symlinks and yazi-root files (/root/.zshrc, /root/.zsh_plugins.txt, /root/.config/nvim, /root/.config/yazi, /usr/local/bin/yazi-root, /usr/local/sbin/yazi)?" || return 0

  local links=(
    /root/.zshrc
    /root/.zsh_plugins.txt
    /root/.config/nvim
    /root/.config/yazi/flavors
    /root/.config/yazi/plugins
    /root/.config/yazi/yazi.toml
  )
  for f in "${links[@]}"; do
    if sudo test -L "$f"; then
      sudo rm -f "$f" && success "Removed $f"
    else
      warn "$f not found or not a symlink, skipping"
    fi
  done

  local root_files=(
    /root/.config/yazi/theme.toml
    /root/.config/yazi/keymap.toml
    "${installed_root_files[@]}"
  )
  for f in "${root_files[@]}"; do
    if sudo test -f "$f"; then
      sudo rm -f "$f" && success "Removed $f"
    else
      warn "$f not found or not a regular file, skipping"
    fi
  done

  if sudo test -d /root/.config/yazi && [[ -z "$(sudo find /root/.config/yazi -mindepth 1 -print -quit 2>/dev/null)" ]]; then
    if sudo rmdir /root/.config/yazi; then success "Removed empty /root/.config/yazi"; fi
  fi
}

# Prompts to disable greetd, keyd, sshd, the snapper and paccache timers, Syncthing, the user units in USER_UNITS_TO_DISABLE and
# linger, and to remove the calendar cache, for each one that is currently enabled.
disable_services() {
  [[ $OPT_SERVICES -eq 0 ]] && return

  if systemctl is-enabled greetd &>/dev/null; then
    confirm "Disable greetd?" && sudo systemctl disable greetd && success "greetd disabled"
  fi

  if systemctl is-enabled keyd &>/dev/null; then
    confirm "Disable keyd?" && sudo systemctl disable --now keyd && success "keyd disabled"
  fi

  # Only an sshd that `just ssh-server` set up: disabling one this repo never touched could cut off remote access.
  if [[ -f /etc/ssh/sshd_config.d/10-tailnet-only.conf ]] && systemctl is-enabled sshd &>/dev/null; then
    confirm "Disable the SSH server (sshd) set up by just ssh-server?" && sudo systemctl disable --now sshd && success "sshd disabled"
  fi

  # Only the timers: deleting snapshots or the config would throw away restore points.
  if systemctl is-enabled snapper-timeline.timer &>/dev/null; then
    confirm "Disable the snapper timers (snapshots and the config are kept)?" && sudo systemctl disable --now snapper-timeline.timer snapper-cleanup.timer && success "snapper timers disabled"
  fi

  # A unit that is not installed is not enabled, so it is skipped; a failed disable warns and the run goes on.
  local unit
  for unit in "${USER_UNITS_TO_DISABLE[@]}"; do
    if systemctl --user is-enabled "$unit" &>/dev/null; then
      if confirm "Disable $unit?"; then
        if systemctl --user disable --now "$unit"; then success "$unit disabled"; else warn "Could not disable $unit"; fi
      fi
    fi
  done

  # Only the timer and the unit: the pacman cache and the Syncthing data are kept.
  if systemctl is-enabled paccache.timer &>/dev/null; then
    if confirm "Disable the paccache timer?"; then
      if sudo systemctl disable --now paccache.timer; then success "paccache timer disabled"; else warn "Could not disable paccache.timer"; fi
    fi
  fi

  if systemctl --user is-enabled syncthing.service &>/dev/null; then
    if confirm "Disable Syncthing (its data stays)?"; then
      if systemctl --user disable --now syncthing.service; then success "Syncthing disabled"; else warn "Could not disable syncthing.service"; fi
      info "Syncthing data stays in $(syncthing_home)"
    fi
  fi

  # Linger is on only for an agent host, which the plans-serve drop-in marks.
  if [[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/plans-serve.service.d/agent-host.conf" ]]; then
    if confirm "Turn off linger for $USER (set by --agent-host)?"; then
      if loginctl disable-linger "$USER"; then success "linger disabled"; else warn "Could not disable linger"; fi
    fi
  fi

  # The cache holds event titles and attendees, so offer to delete it with the timer.
  local calendar_cache="${XDG_CACHE_HOME:-$HOME/.cache}/calendar"
  if [[ -d "$calendar_cache" ]]; then
    if confirm "Remove the calendar cache ($calendar_cache)?"; then rm -rf "$calendar_cache" && success "calendar cache removed"; fi
  fi
}

# Removes the voxtype GPU files that setup_voxtype writes. A gpu.conf that is a dotfiles symlink is the unstow's to remove.
remove_voxtype_gpu_files() {
  local gpu_conf="$HOME/.config/systemd/user/voxtype.service.d/gpu.conf"
  local gpu_env="$HOME/.local/state/voxtype/gpu.env"
  [[ -f $gpu_conf && ! -L $gpu_conf ]] || [[ -f $gpu_env ]] || return 0
  confirm "Remove the voxtype GPU files ($gpu_conf, $gpu_env)?" || return 0
  if [[ -f $gpu_conf && ! -L $gpu_conf ]]; then rm -f "$gpu_conf" && success "Removed $gpu_conf"; fi
  if [[ -f $gpu_env ]]; then rm -f "$gpu_env" && success "Removed $gpu_env"; fi
}

# The drop-in install.sh wrote to point shadow-reap.service at its checkout; it is not stowed, so the unstow leaves it.
# Under $HOME/.config like the stowed units (the stow target is ~), whatever XDG_CONFIG_HOME says.
remove_shadow_reap_dropin() {
  local dropin_dir="$HOME/.config/systemd/user/shadow-reap.service.d"
  [[ -f $dropin_dir/checkout.conf ]] || return 0
  rm -f "$dropin_dir/checkout.conf" && success "Removed $dropin_dir/checkout.conf"
  rmdir "$dropin_dir" 2>/dev/null || true
}

# Reverts the default shell to bash if it was changed to zsh by the installer.
revert_shell() {
  local zsh_path bash_path
  zsh_path="$(which zsh 2>/dev/null || true)"
  bash_path="$(which bash)"

  if [[ -n "$zsh_path" && "$SHELL" == "$zsh_path" ]]; then
    confirm "Revert default shell from zsh to bash?" || return 0
    sudo usermod -s "$bash_path" "$USER"
    success "Default shell reverted to bash (takes effect on next login)"
  fi
}

# Prints instructions for components the script cannot safely remove automatically.
print_manual_steps() {
  cat <<'EOF'

 !  The following were NOT removed, uninstall manually if desired:

    System packages
      Arch : sudo pacman -Rs <pkg>
      List installed from this repo: see packages/arch.ini

    Cargo packages
      cargo uninstall <pkg>
      List installed: cat ~/.cargo/.crates.toml

    Rust / rustup
      rustup self uninstall
      Docs: https://rust-lang.github.io/rustup/installation/index.html

    Oh My Zsh
      $ZSH/tools/uninstall.sh
      Docs: https://github.com/ohmyzsh/ohmyzsh#uninstalling-oh-my-zsh

    tmuxifier
      rm -rf ~/.tmuxifier

    Tailscale (enabled by just ssh-server)
      sudo systemctl disable --now tailscaled

    input group (added for voxtype)
      sudo gpasswd -d "$USER" input

    pacman.conf tuning
      sudo "${EDITOR:-nano}" /etc/pacman.conf
      Remove Color, ILoveCandy, VerbosePkgLists and ParallelDownloads from [options] if you did not have them before.

    greetd keyring unlock (PAM)
      sudo "${EDITOR:-nano}" /etc/pam.d/greetd
      Remove the two pam_gnome_keyring.so lines (auth and session).

EOF
  # Only the checkouts repos/ links to, never all of $GITHUB_DIR, which holds unrelated work.
  local repo_paths=("$REPOS_DIR") link
  for link in "$REPOS_DIR"/*; do
    # A link whose checkout was moved or deleted has nothing left to remove, and `readlink -f` would fail under `set -e`.
    if [[ -L "$link" && -e "$link" ]]; then repo_paths+=("$(readlink -f "$link")"); fi
  done
  local rm_cmd
  rm_cmd="rm -rf$(printf ' %q' "${repo_paths[@]}")"
  cat <<EOF
    Cloned repos (repos/ in the dotfiles checkout, plus the $GITHUB_DIR checkouts it links to)
      $rm_cmd
      Review each first, linked checkouts may hold work you want to keep.

EOF
}

main() {
  parse_args "$@"
  require_arch

  echo ""
  info "Oasis dotfiles uninstall: $DISTRO"
  echo ""

  require_cmd sudo stow

  # The readers check the table too, but by then the unstow has run: a broken table must stop the run before its first change.
  if [[ $OPT_SYSTEM_FILES -eq 1 ]]; then
    # shellcheck disable=SC2034  # only the read matters here
    local checked_paths word
    for word in greeter system root; do read_uninstall_paths checked_paths "$word"; done
  fi

  # Disable first: a unit is only enabled while its file still exists, and unstowing removes the file.
  disable_services
  unstow_packages
  # The removed unit links leave the manager with stale units until it reloads.
  if [[ $OPT_SERVICES -eq 1 ]]; then systemctl --user daemon-reload || warn "User systemd did not reload"; fi
  remove_repo_links
  remove_voxtype_gpu_files
  remove_shadow_reap_dropin
  # Checked even under --no-services: greetd stays enabled there, so its files must stay too.
  if systemctl is-enabled greetd &>/dev/null; then GREETD_ENABLED=1; fi
  remove_system_files
  remove_root_symlinks
  revert_shell
  print_manual_steps

  success "Done!"
}

# Sourcing the file (tests/uninstall-order.sh) loads the functions without running the uninstall.
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
