#!/usr/bin/env bash
# One row per tracked file under system/, and what each part of the repo does with it: the one table to edit when such a file is added or moved.
# The destination is always / + path, so a row cannot send a file anywhere else. The system-files check step requires the rows to match `git ls-files system`.
# Read by lib/install/system.sh, uninstall.sh, .claude/skills/ship-batch/post-merge.sh and lib/check/steps/system-files.sh.
#
#   path       relative to system/
#   mode       of the installed copy
#   install    who installs it: system (install_system_files), firefox (its Firefox block), or the step that keeps its own code
#              (greetd, greeter, ssh, pacman, root). none = nothing installs it
#   apply      copy = `just system-apply` copies it; refresh = it does so only where the file is installed already, because the install
#              asks first; skip = another command owns it
#   uninstall  system; greeter (kept while greetd is enabled); root (remove_root_symlinks); tree (its directory is a literal in uninstall.sh
#              and goes whole); keep = not removed
#   reload     the run_system_reload word for the program that reads the file, - for none
#
# Row order is the removal order: a pacman hook comes before the script it Execs, and autoconfig.js before the mozilla.cfg it names.
SYSTEM_FILES=(
  # path                                                  mode install apply   uninstall reload
  'etc/greetd/config.toml                                 644 greetd  refresh greeter -'
  'etc/greetd/kitty.conf                                  644 greetd  refresh greeter -'
  'etc/greetd/hyprland.lua                                644 greeter skip    greeter -'
  'etc/greetd/.luarc.json                                 644 none    skip    greeter -'
  'etc/greetd/quickshell/Fonts.qml                        644 greeter skip    tree    -'
  'etc/greetd/quickshell/Greeter.qml                      644 greeter skip    tree    -'
  'etc/greetd/quickshell/GreeterAudio.qml                 644 greeter skip    tree    -'
  'etc/greetd/quickshell/GreeterCtx.qml                   644 greeter skip    tree    -'
  'etc/greetd/quickshell/GreeterSimple.qml                644 greeter skip    tree    -'
  'etc/greetd/quickshell/GreeterSurface.qml               644 greeter skip    tree    -'
  'etc/greetd/quickshell/safe-hyprland.lua                644 greeter skip    tree    -'
  'etc/greetd/quickshell/shell.qml                        644 greeter skip    tree    -'
  'usr/local/bin/qs-greeter                               755 greeter skip    greeter -'
  'etc/tuigreet/config.toml                               644 greetd  skip    greeter -'
  'usr/local/bin/tuigreet-oasis                           755 greetd  refresh greeter -'
  # Goes with the greeter, not with system: tuigreet-oasis runs setvtrgb on it.
  'etc/vtrgb-oasis                                        644 system  copy    greeter -'
  'etc/keyd/default.conf                                  644 system  copy    system  keyd'
  # ydotool (Cursor submap drag and drop) writes /dev/uinput; the rule gives the seat user that device only, not the input group.
  'etc/udev/rules.d/70-dotfiles-uinput.rules              644 system  copy    system  udev'
  'etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules  644 system  copy    system  udev'
  # A lower CPUWeight on the user manager lets the login session (Hyprland, Firefox) win contended CPU.
  'etc/systemd/system/user@.service.d/50-cpuweight.conf   644 system  copy    system  systemd'
  'etc/pacman.d/hooks/voxtype-gpu-setup.hook              644 system  copy    system  -'
  'usr/local/bin/voxtype-gpu-setup                        755 system  copy    system  -'
  'usr/lib/firefox/defaults/pref/autoconfig.js            644 firefox skip    system  -'
  'usr/lib/firefox/mozilla.cfg                            644 firefox skip    system  -'
  'etc/ssh/sshd_config.d/10-tailnet-only.conf             644 ssh     skip    system  -'
  'etc/makepkg.conf.d/oasis.conf                          644 pacman  refresh system  -'
  'usr/local/bin/yazi-root                                755 root    skip    root    -'
  'usr/local/sbin/yazi                                    755 root    skip    root    -'
)

# Whether $2 is a word that column $1 knows.
_system_files_word() {
  case $1:$2 in
  mode:644 | mode:755) ;;
  install:system | install:greetd | install:greeter | install:ssh | install:pacman | install:firefox | install:root | install:none) ;;
  apply:copy | apply:refresh | apply:skip) ;;
  uninstall:system | uninstall:greeter | uninstall:root | uninstall:tree | uninstall:keep) ;;
  reload:udev | reload:systemd | reload:keyd | reload:-) ;;
  *) return 1 ;;
  esac
}

# Fails, naming the row, unless every row is sound. Readers pass these paths to sudo install and sudo rm, so one bad row refuses the whole table.
_system_files_valid() {
  local row path mode install apply uninstall reload extra seen=$'\n'
  local path_re='^(etc|usr)/[A-Za-z0-9@._/-]+$'
  if [[ ${#SYSTEM_FILES[@]} -eq 0 ]]; then
    echo 'system-files: the table is empty' >&2
    return 1
  fi
  for row in "${SYSTEM_FILES[@]}"; do
    IFS=' ' read -r path mode install apply uninstall reload extra <<<"$row"
    # read stops at a newline, which hides the rest of the row.
    if [[ $row == *$'\n'* || -n $extra || ! $path =~ $path_re || $path == *..* || /$path/ == */./* || /$path/ == *//* || $seen == *$'\n'"$path"$'\n'* ]] ||
      ! _system_files_word mode "$mode" || ! _system_files_word install "$install" || ! _system_files_word apply "$apply" ||
      ! _system_files_word uninstall "$uninstall" || ! _system_files_word reload "$reload"; then
      printf 'system-files: bad row: %s\n' "$row" >&2
      return 1
    fi
    seen+=$path$'\n'
  done
}

# Prints the paths of the rows whose column $1 holds $2, in table order. Fails, printing none, on a bad row or an unknown column or word.
# Do not read it through `mapfile < <(...)`: that drops the status, so a bad table looks like an empty list.
system_files() {
  local row path mode install apply uninstall reload
  if ! _system_files_word "$1" "$2"; then
    printf 'system-files: no column %s with the word %s\n' "$1" "$2" >&2
    return 1
  fi
  _system_files_valid || return 1
  for row in "${SYSTEM_FILES[@]}"; do
    # shellcheck disable=SC2034  # read through ${!1}
    IFS=' ' read -r path mode install apply uninstall reload <<<"$row"
    if [[ ${!1} == "$2" ]]; then printf '%s\n' "$path"; fi
  done
}

# Prints column $2 of the row for path $1. Fails on a bad row, an unknown path or an unknown column.
system_file_field() {
  local row path mode install apply uninstall reload
  _system_files_valid || return 1
  case $2 in
  mode | install | apply | uninstall | reload) ;;
  *) return 1 ;;
  esac
  for row in "${SYSTEM_FILES[@]}"; do
    # shellcheck disable=SC2034  # read through ${!2}
    IFS=' ' read -r path mode install apply uninstall reload <<<"$row"
    if [[ $path == "$1" ]]; then
      printf '%s\n' "${!2}"
      return 0
    fi
  done
  return 1
}

# Prints the command that runs the installer of install word $1. A word with no recipe of its own (system, firefox, greetd, pacman, and
# root or none for a caller that does not special-case them) is installed by ./install.sh. Does not validate: the table check owns that.
system_installer_command() {
  case $1 in
  greeter) echo 'just greeter-sync --install' ;;
  ssh) echo 'just ssh-server' ;;
  *) echo './install.sh' ;;
  esac
}
