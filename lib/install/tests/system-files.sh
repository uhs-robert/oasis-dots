#!/usr/bin/env bash
# Tests the SYSTEM_FILES table: golden lists for each install, apply, uninstall and reload word, so a changed column value also changes this
# file, the paths uninstall.sh handles with sudo stubbed, and bad tables, which must print no path and remove nothing.
# UNINSTALL_SH points the removal cases at another copy of the script (used to compare the old and new path sets).
# shellcheck disable=SC2030,SC2031  # run_removal sets SYSTEM_FILES in its subshell on purpose
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
uninstall_sh=${UNINSTALL_SH:-$repo_dir/uninstall.sh}
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" USER=tester
mkdir -p "$HOME"

source "$repo_dir/lib/common/system-files.sh"

failures=0
fail() {
  printf 'FAIL %s\n' "$1" >&2
  failures=$((failures + 1))
}
expect_same() { # name expected actual
  [[ $2 == "$3" ]] || fail "$1 (< expected, > got): $(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3"))"
}
expect_rows() { # column word, the expected paths on stdin
  local expected actual
  expected=$(cat)
  actual=$(system_files "$1" "$2") || fail "system_files $1 $2 failed"
  expect_same "rows with $1=$2" "$expected" "$actual"
}

greeter_quickshell='etc/greetd/quickshell/Fonts.qml
etc/greetd/quickshell/Greeter.qml
etc/greetd/quickshell/GreeterAudio.qml
etc/greetd/quickshell/GreeterCtx.qml
etc/greetd/quickshell/GreeterSimple.qml
etc/greetd/quickshell/GreeterSurface.qml
etc/greetd/quickshell/safe-hyprland.lua
etc/greetd/quickshell/shell.qml'

expect_rows install system <<'ROWS'
etc/vtrgb-oasis
etc/keyd/default.conf
etc/udev/rules.d/70-dotfiles-uinput.rules
etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules
etc/systemd/system/user@.service.d/50-cpuweight.conf
etc/pacman.d/hooks/voxtype-gpu-setup.hook
usr/local/bin/voxtype-gpu-setup
ROWS
expect_rows install greetd <<'ROWS'
etc/greetd/config.toml
etc/greetd/kitty.conf
etc/tuigreet/config.toml
usr/local/bin/tuigreet-oasis
ROWS
expect_rows install greeter <<ROWS
etc/greetd/hyprland.lua
$greeter_quickshell
usr/local/bin/qs-greeter
ROWS
expect_rows install firefox <<'ROWS'
usr/lib/firefox/defaults/pref/autoconfig.js
usr/lib/firefox/mozilla.cfg
ROWS
expect_rows install ssh <<<'etc/ssh/sshd_config.d/10-tailnet-only.conf'
expect_rows install pacman <<<'etc/makepkg.conf.d/oasis.conf'
expect_rows install root <<'ROWS'
usr/local/bin/yazi-root
usr/local/sbin/yazi
ROWS
expect_rows install none <<<'etc/greetd/.luarc.json'

expect_rows apply copy <<'ROWS'
etc/vtrgb-oasis
etc/keyd/default.conf
etc/udev/rules.d/70-dotfiles-uinput.rules
etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules
etc/systemd/system/user@.service.d/50-cpuweight.conf
etc/pacman.d/hooks/voxtype-gpu-setup.hook
usr/local/bin/voxtype-gpu-setup
ROWS
expect_rows apply refresh <<'ROWS'
etc/greetd/config.toml
etc/greetd/kitty.conf
usr/local/bin/tuigreet-oasis
etc/makepkg.conf.d/oasis.conf
ROWS
expect_rows apply skip <<ROWS
etc/greetd/hyprland.lua
etc/greetd/.luarc.json
$greeter_quickshell
usr/local/bin/qs-greeter
etc/tuigreet/config.toml
usr/lib/firefox/defaults/pref/autoconfig.js
usr/lib/firefox/mozilla.cfg
etc/ssh/sshd_config.d/10-tailnet-only.conf
usr/local/bin/yazi-root
usr/local/sbin/yazi
ROWS

expect_rows uninstall greeter <<'ROWS'
etc/greetd/config.toml
etc/greetd/kitty.conf
etc/greetd/hyprland.lua
etc/greetd/.luarc.json
usr/local/bin/qs-greeter
etc/tuigreet/config.toml
usr/local/bin/tuigreet-oasis
etc/vtrgb-oasis
ROWS
expect_rows uninstall system <<'ROWS'
etc/keyd/default.conf
etc/udev/rules.d/70-dotfiles-uinput.rules
etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules
etc/systemd/system/user@.service.d/50-cpuweight.conf
etc/pacman.d/hooks/voxtype-gpu-setup.hook
usr/local/bin/voxtype-gpu-setup
usr/lib/firefox/defaults/pref/autoconfig.js
usr/lib/firefox/mozilla.cfg
etc/ssh/sshd_config.d/10-tailnet-only.conf
etc/makepkg.conf.d/oasis.conf
ROWS
expect_rows uninstall root <<'ROWS'
usr/local/bin/yazi-root
usr/local/sbin/yazi
ROWS
expect_rows uninstall tree <<<"$greeter_quickshell"
expect_rows uninstall keep <<<''
expect_rows reload keyd <<<'etc/keyd/default.conf'
expect_rows reload udev <<'ROWS'
etc/udev/rules.d/70-dotfiles-uinput.rules
etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules
ROWS
expect_rows reload systemd <<<'etc/systemd/system/user@.service.d/50-cpuweight.conf'
expect_rows mode 755 <<'ROWS'
usr/local/bin/qs-greeter
usr/local/bin/tuigreet-oasis
usr/local/bin/voxtype-gpu-setup
usr/local/bin/yazi-root
usr/local/sbin/yazi
ROWS

[[ $(system_file_field usr/local/bin/qs-greeter install) == greeter ]] || fail 'system_file_field does not print the field'
system_file_field etc/passwd mode && fail 'system_file_field takes an unknown path'
system_file_field usr/local/bin/qs-greeter path && fail 'system_file_field takes an unknown column'
system_files uninstall greeters 2>/dev/null && fail 'system_files takes an unknown word'
system_files path etc/vtrgb-oasis 2>/dev/null && fail 'system_files takes an unknown column'

# Runs "$2..." after sourcing uninstall.sh with sudo stubbed, SYSTEM_FILES as the caller left it, and greetd enabled when $1 is 1. Not for use in
# `if` or `||`: that would switch off the set -e of uninstall.sh. /etc is read for -f tests only.
run_removal() {
  local greetd_enabled=$1 rows=("${SYSTEM_FILES[@]}")
  shift
  : >"$scratch/sudo.log"
  (
    # shellcheck disable=SC1090
    source "$uninstall_sh"
    # shellcheck disable=SC2034  # read by uninstall.sh
    OPT_YES=1 GREETD_ENABLED=$greetd_enabled SYSTEM_FILES=("${rows[@]}")
    # shellcheck disable=SC2329
    {
      sudo() { printf '%s\n' "$*" >>"$scratch/sudo.log"; }
      uninstall_desertfox_browser_module() { :; }
    }
    "$@"
    echo finished
  ) >"$scratch/out" 2>&1 </dev/null
}
# The installed paths the run handled: a stubbed removal, or a file this machine does not have.
handled_paths() { grep -oE '(/[^ ]+ (not found|kept)|Removed /[^ ]+)' "$scratch/out" | grep -oE '/[^ :]+' | LC_ALL=C sort; }

system_paths='/etc/keyd/default.conf
/etc/makepkg.conf.d/oasis.conf
/etc/pacman.d/hooks/voxtype-gpu-setup.hook
/etc/ssh/sshd_config.d/10-tailnet-only.conf
/etc/systemd/system/user@.service.d/50-cpuweight.conf
/etc/udev/rules.d/70-dotfiles-uinput.rules
/etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules
/usr/lib/firefox/bigicons.uc.js
/usr/lib/firefox/chrome.d
/usr/lib/firefox/defaults/pref/autoconfig.js
/usr/lib/firefox/mozilla.cfg
/usr/local/bin/voxtype-gpu-setup'
greeter_paths='/etc/greetd/.luarc.json
/etc/greetd/admin_user
/etc/greetd/config.toml
/etc/greetd/hyprland.lua
/etc/greetd/kitty.conf
/etc/greetd/monitors.lua
/etc/greetd/quickshell
/etc/tuigreet/config.toml
/etc/vtrgb-oasis
/usr/local/bin/qs-greeter
/usr/local/bin/tuigreet-oasis
/var/lib/qs-greeter
/var/log/qs-greeter.log'
root_paths='/root/.config/nvim
/root/.config/yazi/flavors
/root/.config/yazi/keymap.toml
/root/.config/yazi/plugins
/root/.config/yazi/theme.toml
/root/.config/yazi/yazi.toml
/root/.zsh_plugins.txt
/root/.zshrc
/usr/local/bin/yazi-root
/usr/local/sbin/yazi'

run_removal 1 remove_system_files
expect_same 'removal with greetd enabled' "$system_paths" "$(handled_paths)"
run_removal 0 remove_system_files
expect_same 'removal with greetd disabled' "$(printf '%s\n' "$system_paths" "$greeter_paths" | LC_ALL=C sort)" "$(handled_paths)"
run_removal 0 remove_root_symlinks
# The stubbed find prints nothing, so the empty-directory line is the last one.
expect_same 'root removal' "$root_paths" "$(handled_paths)"

if [[ $uninstall_sh != "$repo_dir/uninstall.sh" ]]; then exit $((failures > 0)); fi

# $1 names the case, SYSTEM_FILES holds the bad table. With `set -e` off or on, the removal must stop before its prompt and before any sudo.
expect_refused() {
  local printed
  printed=$(system_files uninstall system 2>/dev/null) && fail "$1: system_files passes"
  [[ -z $printed ]] || fail "$1: system_files prints paths"
  system_file_field etc/vtrgb-oasis mode >/dev/null 2>&1 && fail "$1: system_file_field passes"
  local step
  for step in remove_system_files remove_root_symlinks; do
    run_removal 0 "$step" && fail "$1: $step exits 0"
    run_removal 0 "$step"
    grep -q 'finished\|\[?\]' "$scratch/out" && fail "$1: $step goes on"
    grep -q '^.*✗.*system-files.sh' "$scratch/out" || fail "$1: $step does not name the table: $(cat "$scratch/out")"
    [[ -s $scratch/sudo.log ]] && fail "$1: $step runs sudo"
  done
}
good_rows=("${SYSTEM_FILES[@]}")
bad_rows=(
  'etc/../home/x 644 system copy system -'
  'etc/x/.. 644 system copy system -'
  '/etc/x 644 system copy system -'
  'home/x 644 system copy system -'
  'usr 644 system copy system -'
  'etc//x 644 system copy system -'
  'etc/./x 644 system copy system -'
  'etc/x/ 644 system copy system -'
  'etc/* 644 system copy system -'
  'etc/;x 644 system copy system -'
  'etc/x 777 system copy system -'
  'etc/x 644 nobody copy system -'
  'etc/x 644 system maybe system -'
  'etc/x 644 system copy remove -'
  'etc/x 644 system copy system grub'
  'etc/x 644 system copy system'
  'etc/x 644 system copy system - more'
  $'etc/x 644 system copy system -\netc/y 644 system copy system -'
  'etc/vtrgb-oasis 644 system copy system -'
  ''
)
for row in "${bad_rows[@]}"; do
  SYSTEM_FILES=("${good_rows[@]}" "$row")
  expect_refused "row '$row'"
done
SYSTEM_FILES=()
expect_refused 'an empty table'
SYSTEM_FILES=('etc/vtrgb-oasis 644 system copy keep -')
run_removal 0 remove_system_files
grep -q 'has no uninstall=greeter row' "$scratch/out" || fail 'a table without greeter rows is not refused'
[[ -s $scratch/sudo.log ]] && fail 'a table without greeter rows runs sudo'

exit $((failures > 0))
