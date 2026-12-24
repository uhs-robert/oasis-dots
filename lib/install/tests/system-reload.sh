#!/usr/bin/env bash
# Tests the copy loop and the reloads of install_system_files, and that uninstall.sh reloads udev and systemd but never keyd.
# Nothing here reaches the running keyd, udev, systemd or /etc: PATH holds stubs only while the code runs, sudo is a logging function, and
# system_file_differs, which compares with the live /etc, is replaced.
# shellcheck disable=SC2016  # the stubs and the install.sh line hold their variables unexpanded
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home" DOTFILES_DIR="$repo_dir"
log=$scratch/log
mkdir -p "$HOME" "$scratch/with_keyd" "$scratch/without_keyd"

source "$repo_dir/lib/common/output.sh"
source "$repo_dir/lib/install/system.sh"

# An unprivileged call is logged with a "stub" prefix. keyd is only looked up, so its stub must never run.
for dir in with_keyd without_keyd; do
  printf '#!/bin/bash\necho "stub systemctl $*" >>"$T_LOG"\nexit "$T_INACTIVE"\n' >"$scratch/$dir/systemctl"
  printf '#!/bin/bash\necho "stub udevadm $*" >>"$T_LOG"\n' >"$scratch/$dir/udevadm"
done
printf '#!/bin/bash\necho "stub keyd $*" >>"$T_LOG"\n' >"$scratch/with_keyd/keyd"
chmod +x "$scratch"/with*_keyd/*

failures=0
case_name=''
fail() {
  printf 'FAIL %s: %s\n' "$case_name" "$1" >&2
  failures=$((failures + 1))
}

# shellcheck disable=SC2329  # called by the code under test
sudo() {
  printf '%s\n' "$*" >>"$log"
  [[ $'\n'$sudo_fails_on$'\n' == *$'\n'"$*"$'\n'* ]] || return 0
  echo "raw error: $*" >&2
  return 1
}

# Runs the command under install.sh's shell options. Not for use in `if` or `||`: that would switch off set -e. The caller sets
# conf_differs (0 = yes), keyd_dir, inactive and sudo_fails_on (one command per line).
run() {
  : >"$log"
  (
    set -euo pipefail
    export T_LOG=$log T_INACTIVE=$inactive
    # shellcheck disable=SC2123  # only the stubs are on it
    PATH=$scratch/$keyd_dir
    # shellcheck disable=SC2329
    system_file_differs() {
      echo "compare $1" >>"$log"
      return "$conf_differs"
    }
    "$@"
    echo finished
  ) >"$scratch/out" 2>&1 </dev/null
}
reset_case() {
  case_name=$1
  conf_differs=0 keyd_dir=with_keyd inactive=0 sudo_fails_on='none'
}
finished() { grep -qx finished "$scratch/out" || fail "the run did not go on: $(tail -n2 "$scratch/out")"; }
stopped() { if grep -qx finished "$scratch/out"; then fail 'the run went on'; fi; }
# The Firefox block depends on what this machine has installed, so its lines are left out.
expect_log() {
  local expected actual
  expected=$(cat)
  actual=$(grep -v '/usr/lib/firefox' "$log")
  [[ $actual == "$expected" ]] || fail "wrong calls (< expected, > got): $(diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual"))"
}

copies='install -Dm644 system/etc/vtrgb-oasis /etc/vtrgb-oasis
compare etc/keyd/default.conf
install -Dm644 system/etc/keyd/default.conf /etc/keyd/default.conf
install -Dm644 system/etc/udev/rules.d/70-dotfiles-uinput.rules /etc/udev/rules.d/70-dotfiles-uinput.rules
install -Dm644 system/etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules /etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules
install -Dm644 system/etc/systemd/system/user@.service.d/50-cpuweight.conf /etc/systemd/system/user@.service.d/50-cpuweight.conf
install -Dm644 system/etc/pacman.d/hooks/voxtype-gpu-setup.hook /etc/pacman.d/hooks/voxtype-gpu-setup.hook
install -Dm755 system/usr/local/bin/voxtype-gpu-setup /usr/local/bin/voxtype-gpu-setup'
copies_and_reloads="$copies
udevadm control --reload
modprobe uinput
udevadm trigger --name-match=uinput
systemctl daemon-reload"
is_active='stub systemctl is-active --quiet keyd'

reset_case 'a changed keyd config is checked and reloaded after every copy'
run install_system_files
finished
expect_log <<<"$copies_and_reloads"$'\n'"$is_active"$'\nkeyd check\nkeyd reload'
grep -q 'JMTek.*replug.*reboot' "$scratch/out" || fail 'the JMTek note is not printed'
first_firefox=$(grep -n '/usr/lib/firefox' "$log" | head -n1 | cut -d: -f1)
reload=$(grep -nx 'keyd reload' "$log" | cut -d: -f1)
if [[ -n $first_firefox && -n $reload ]] && ! ((reload < first_firefox)); then fail 'keyd reloads after the Firefox block'; fi

reset_case 'an unchanged keyd config is not reloaded'
conf_differs=1
run install_system_files
finished
expect_log <<<"$copies_and_reloads"

reset_case 'no keyd on the machine'
keyd_dir=without_keyd
run install_system_files
finished
expect_log <<<"$copies_and_reloads"

reset_case 'a stopped keyd is neither started nor reloaded'
inactive=3
run install_system_files
finished
expect_log <<<"$copies_and_reloads"$'\n'"$is_active"

reset_case 'a config that fails the check is not reloaded'
sudo_fails_on='keyd check'
run install_system_files
finished
expect_log <<<"$copies_and_reloads"$'\n'"$is_active"$'\nkeyd check'
grep -q 'keyd config has errors' "$scratch/out" || fail 'no warning'

reset_case 'a failed reload warns'
sudo_fails_on='keyd reload'
run install_system_files
finished
expect_log <<<"$copies_and_reloads"$'\n'"$is_active"$'\nkeyd check\nkeyd reload'
grep -q 'keyd reload failed' "$scratch/out" || fail 'no warning'

reset_case 'a failed copy stops the install before any reload'
sudo_fails_on='install -Dm755 system/usr/local/bin/voxtype-gpu-setup /usr/local/bin/voxtype-gpu-setup'
run install_system_files
stopped
expect_log <<<"$copies"

reset_case 'a failed udev reload stops the install'
sudo_fails_on='udevadm control --reload'
run install_system_files
stopped
expect_log <<<"$copies"$'\nudevadm control --reload'

# modprobe also fails after a kernel upgrade removed the running kernel's modules, with uinput still loaded.
reset_case 'a failed modprobe still triggers a loaded module without a warning'
sudo_fails_on='modprobe uinput'
run install_system_files
finished
expect_log <<<"$copies_and_reloads"$'\n'"$is_active"$'\nkeyd check\nkeyd reload'
if grep -qE 'uinput module|raw error' "$scratch/out"; then fail "noise: $(cat "$scratch/out")"; fi

# The real trigger fails for a node whose module is not loaded.
reset_case 'a module that cannot be loaded warns and the install goes on'
sudo_fails_on=$'modprobe uinput\nudevadm trigger --name-match=uinput'
run install_system_files
finished
expect_log <<<"$copies_and_reloads"$'\n'"$is_active"$'\nkeyd check\nkeyd reload'
grep -q 'uinput module.*reboot' "$scratch/out" || fail 'no warning'
if grep -q 'raw error' "$scratch/out"; then fail 'the raw errors are printed'; fi

reset_case 'a failed trigger with the module loaded stops the install'
sudo_fails_on='udevadm trigger --name-match=uinput'
run install_system_files
stopped
expect_log <<<"$copies"$'\nudevadm control --reload\nmodprobe uinput\nudevadm trigger --name-match=uinput'

for table in bad empty; do
  reset_case "a table that is $table copies nothing"
  saved_rows=("${SYSTEM_FILES[@]}")
  if [[ $table == bad ]]; then SYSTEM_FILES+=('etc/../x 644 system copy system -'); else SYSTEM_FILES=('etc/x 644 none copy keep -'); fi
  run install_system_files
  stopped
  expect_log <<<''
  SYSTEM_FILES=("${saved_rows[@]}")
done

reset_case '--no-system-files skips the copies and the reloads'
gate=$(grep -xF '  if [[ $OPT_SYSTEM_FILES -eq 1 ]]; then install_system_files; fi' "$repo_dir/install.sh")
[[ -n $gate ]] || fail 'install.sh does not gate install_system_files'
OPT_SYSTEM_FILES=0 run eval "$gate"
finished
expect_log <<<''
OPT_SYSTEM_FILES=1 run eval "$gate"
expect_log <<<"$copies_and_reloads"$'\n'"$is_active"$'\nkeyd check\nkeyd reload'

reset_case 'an unknown reload word fails'
run run_system_reload grub
stopped
expect_log <<<''

case_name='every reload word in the table has a reload'
for word in $(printf '%s\n' "${SYSTEM_FILES[@]}" | awk '$6 != "-" { print $6 }' | sort -u); do
  reset_case "$case_name"
  run run_system_reload "$word"
  finished
done

reset_case 'system_file_differs compares the tracked file with the installed one'
(
  # shellcheck disable=SC2329
  cmp() {
    echo "cmp $*" >>"$log"
    return "$conf_differs"
  }
  : >"$log"
  conf_differs=0
  system_file_differs etc/x && echo 'same content differs'
  conf_differs=1
  system_file_differs etc/x || echo 'other content does not differ'
) >"$scratch/out"
[[ -s $scratch/out ]] && fail "$(cat "$scratch/out")"
expect_log <<<$'cmp -s system/etc/x /etc/x\ncmp -s system/etc/x /etc/x'

case_name='the tracked keyd config passes keyd check'
# With a file argument, keyd check reads that file only: no daemon, no /etc/keyd.
if command -v keyd >/dev/null; then
  keyd check "$repo_dir/system/etc/keyd/default.conf" >"$scratch/out" 2>&1 || fail "$(cat "$scratch/out")"
fi

reset_case 'uninstall reloads udev and systemd, never keyd'
# Sourcing uninstall.sh would turn on its set -e and load every install library, so only these two functions are loaded.
eval "$(awk '/^(read_uninstall_paths|remove_system_files)\(\) \{/,/^}/' "$repo_dir/uninstall.sh")"
# shellcheck disable=SC2329
confirm() { return 0; }
# shellcheck disable=SC2329
uninstall_desertfox_browser_module() { :; }
OPT_SYSTEM_FILES=1 run remove_system_files
finished
grep -qE '^(stub )?keyd|is-active' "$log" && fail 'keyd was called'
[[ $(grep -E '^(udevadm|modprobe|rmdir /etc|systemctl)' "$log") == $'udevadm control --reload\nmodprobe uinput\nudevadm trigger --name-match=uinput\nrmdir /etc/systemd/system/user@.service.d\nsystemctl daemon-reload' ]] || fail "wrong reloads: $(cat "$log")"

exit $((failures > 0))
