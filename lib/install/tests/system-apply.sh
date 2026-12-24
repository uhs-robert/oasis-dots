#!/usr/bin/env bash
# Tests apply_system_files and diff_system_files (just system-apply and system-diff) against a scratch tree that stands for /.
# Nothing here reaches the real sudo, keyd, udev, systemd or /: sudo is a function that refuses a destination outside the scratch
# tree, system_file_destination points there, and PATH holds stubs and the few plain tools the code runs.
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
scratch=$(mktemp -d) || exit 1
trap 'chmod -R u+rwX "${scratch:?}"; rm -rf "${scratch:?}"' EXIT
export HOME="$scratch/home" DOTFILES_DIR="$repo_dir"
log=$scratch/log
tree=$scratch/tree
mkdir -p "$HOME" "$scratch/bin"

source "$repo_dir/lib/common/output.sh"
source "$repo_dir/lib/install/system.sh"
[[ $(system_file_destination etc/keyd/default.conf) == /etc/keyd/default.conf ]] || {
  echo 'FAIL the destination is not / + path' >&2
  exit 1
}

for tool in cmp stat install sort; do ln -s "$(command -v "$tool")" "$scratch/bin/$tool"; done
for tool in systemctl udevadm keyd; do
  # shellcheck disable=SC2016  # expanded when the stub runs
  printf '#!/bin/bash\necho "stub %s $*" >>"$T_LOG"\n' "$tool" >"$scratch/bin/$tool"
done
chmod +x "$scratch"/bin/{systemctl,udevadm,keyd}

failures=0
case_name=''
fail() {
  printf 'FAIL %s: %s\n' "$case_name" "$1" >&2
  failures=$((failures + 1))
}

# Reads its stdin the way the real sudo can, so a `while read` around it loses the rest of the list.
# shellcheck disable=SC2329  # called by the code under test
sudo() {
  local _stdin destination=${*: -1}
  mapfile -t _stdin
  printf '%s\n' "$*" >>"$log"
  [[ $'\n'$reloads_that_fail$'\n' != *$'\n'"$*"$'\n'* ]] || return 3
  [[ $1 == install ]] || return 0
  [[ $destination != "$sudo_fails_on" ]] || return 1
  if [[ $destination != "$tree"/* ]]; then
    echo "REFUSED $destination" >>"$log"
    return 1
  fi
  "$@"
}
# shellcheck disable=SC2329
system_file_destination() { printf '%s/%s\n' "$tree" "$1"; }
# The test user owns the scratch files. installed_owner says what stat reports for them.
# shellcheck disable=SC2329
stat() {
  local out
  out=$(command stat "$@") && printf '%s %s\n' "${out% *}" "$installed_owner"
}

# Runs the function under the recipe's shell options. Not for use in `if` or `||`: that would switch off set -e.
run() {
  : >"$log"
  (
    set -euo pipefail
    export T_LOG=$log
    # shellcheck disable=SC2123  # only the stubs and the linked tools are on it
    PATH=$scratch/bin
    "$@"
    echo finished
  ) >"$scratch/out" 2>&1 </dev/null
}
finished() { grep -qx finished "$scratch/out" || fail "the run did not end: $(tail -n2 "$scratch/out")"; }
stopped() { if grep -qx finished "$scratch/out"; then fail 'the run went on'; fi; }
reset_case() {
  case_name=$1
  sudo_fails_on='none' reloads_that_fail='' installed_owner='0:0'
  [[ ! -d $tree ]] || chmod -R u+rwX "${tree:?}"
  rm -rf "${scratch:?}/tree"
  mkdir -p "$tree"
}
put() { # path: an installed copy with other content
  mkdir -p "$tree/$(dirname "$1")"
  echo other >"$tree/$1"
}
installed() { (cd "$tree" && find . ! -type d -printf '%P\n' | LC_ALL=C sort); }
copied() { grep -F 'install -Dm' "$log" | sed "s#.* $tree/##"; }
expect_same() { # what expected actual
  [[ $2 == "$3" ]] || fail "$1 (< expected, > got): $(diff <(printf '%s\n' "$2") <(printf '%s\n' "$3"))"
}
all_reloads=$'udevadm control --reload\nmodprobe uinput\nudevadm trigger --name-match=uinput\nsystemctl daemon-reload\nstub systemctl is-active --quiet keyd\nkeyd check\nkeyd reload'
expect_reloads() { expect_same 'reloads' "$all_reloads" "$(grep -v 'install -Dm' "$log")"; }

copy_rows='etc/vtrgb-oasis
etc/keyd/default.conf
etc/udev/rules.d/70-dotfiles-uinput.rules
etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules
etc/systemd/system/user@.service.d/50-cpuweight.conf
etc/pacman.d/hooks/voxtype-gpu-setup.hook
usr/local/bin/voxtype-gpu-setup'
refresh_rows='etc/greetd/config.toml
etc/greetd/kitty.conf
usr/local/bin/tuigreet-oasis
etc/makepkg.conf.d/oasis.conf'
sorted() { printf '%s\n' "$@" | LC_ALL=C sort; }
skip_rows=$(system_files apply skip) || fail 'no skip rows'

reset_case 'an empty destination gets the copy rows only'
run apply_system_files
finished
expect_same 'installed files' "$(sorted "$copy_rows")" "$(installed)"
expect_same 'copies, in table order' "$copy_rows" "$(copied)"
expect_reloads
for path in $refresh_rows; do grep -qF "$path is not installed here" "$scratch/out" || fail "no note for $path"; done
# The reloads come after the last copy.
last_copy=$(grep -n 'install -Dm' "$log" | tail -n1 | cut -d: -f1)
first_reload=$(grep -n '^udevadm' "$log" | head -n1 | cut -d: -f1)
((last_copy < first_reload)) || fail 'a reload ran before the last copy'
for path in $copy_rows; do
  cmp -s "$repo_dir/system/$path" "$tree/$path" || fail "$path has other content"
  mode=644
  [[ $path == usr/local/bin/* ]] && mode=755
  [[ $(command stat -c %a "$tree/$path") == "$mode" ]] || fail "$path is not $mode"
done

reset_case 'refresh rows that are installed are copied, 11 files in all'
for path in $refresh_rows; do put "$path"; done
run apply_system_files
finished
expect_same 'installed files' "$(sorted "$copy_rows" "$refresh_rows")" "$(installed)"
for path in $refresh_rows; do cmp -s "$repo_dir/system/$path" "$tree/$path" || fail "$path was not refreshed"; done

reset_case 'skip rows are never written'
for path in $skip_rows; do put "$path"; done
run apply_system_files
finished
for path in $skip_rows; do [[ $(cat "$tree/$path") == other ]] || fail "$path was written"; done
for path in $skip_rows; do grep -qE "(^|[ :])/$path( |\$)" "$scratch/out" || fail "$path is not on the printed skip list"; done

reset_case 'the reloads run with nothing to copy'
for path in $refresh_rows; do put "$path"; done
run apply_system_files
run apply_system_files
finished
expect_same 'copies' '' "$(copied)"
expect_reloads

reset_case 'a wrong mode and a wrong owner count as different'
run apply_system_files
chmod 755 "$tree/etc/keyd/default.conf"
run apply_system_files
expect_same 'copies' etc/keyd/default.conf "$(copied)"
[[ $(command stat -c %a "$tree/etc/keyd/default.conf") == 644 ]] || fail 'the mode was not repaired'
installed_owner='1000:1000'
run apply_system_files
expect_same 'copies' "$copy_rows" "$(copied)"

reset_case 'an unreadable installed copy counts as different'
run apply_system_files
chmod 000 "$tree/etc/vtrgb-oasis"
run diff_system_files
grep -qxF "differs: $tree/etc/vtrgb-oasis" "$scratch/out" || fail 'system-diff does not list it'
run apply_system_files
expect_same 'copies' etc/vtrgb-oasis "$(copied)"

reset_case 'a symlink at a destination is replaced and its target untouched'
for path in etc/keyd/default.conf etc/greetd/config.toml; do
  mkdir -p "$tree/$(dirname "$path")"
  # The target holds the same content, so only the link itself is different.
  cp "$repo_dir/system/$path" "$scratch/target"
  chmod 644 "$scratch/target"
  ln -s "$scratch/target" "$tree/$path"
  before=$(command stat -c '%i %a %Y' "$scratch/target")
  run apply_system_files
  finished
  [[ -f $tree/$path && ! -L $tree/$path ]] || fail "$path is still a link"
  [[ $(command stat -c '%i %a %Y' "$scratch/target") == "$before" ]] || fail "the target of $path changed"
done
ln -s "$scratch/gone" "$tree/etc/greetd/kitty.conf"
run apply_system_files
[[ -f $tree/etc/greetd/kitty.conf && ! -L $tree/etc/greetd/kitty.conf && ! -e $scratch/gone ]] || fail 'a dangling link was followed or kept'

reset_case 'a symlink to a directory at a destination is replaced and the directory stays empty'
mkdir -p "$tree/etc" "$scratch/link_target"
ln -s "$scratch/link_target" "$tree/etc/vtrgb-oasis"
run apply_system_files
finished
[[ -f $tree/etc/vtrgb-oasis && ! -L $tree/etc/vtrgb-oasis ]] || fail 'it is still a link'
[[ -z $(ls -A "$scratch/link_target") ]] || fail 'a file was written into the directory'

reset_case 'a directory at a destination fails and is not entered'
mkdir -p "$tree/etc/vtrgb-oasis"
run apply_system_files
status=$?
[[ $status -ne 0 ]] || fail 'it exits 0'
stopped
[[ -z $(ls -A "$tree/etc/vtrgb-oasis") ]] || fail 'a file was written into the directory'
grep -q 'vtrgb-oasis was not copied' "$scratch/out" || fail 'the file is not named'
expect_same 'copies' etc/vtrgb-oasis "$(copied)"

reset_case 'the modes of existing directories do not change'
for path in $refresh_rows $copy_rows; do put "$path"; done
(cd "$tree" && find . -type d -exec chmod 711 {} +)
chmod 750 "$tree/etc/keyd"
chmod 775 "$tree/usr/local/bin"
chmod 555 "$tree"
before=$(cd "$tree" && find . -type d -printf '%m %p\n' | sort)
run apply_system_files
finished
expect_same 'directory modes' "$before" "$(cd "$tree" && find . -type d -printf '%m %p\n' | sort)"
expect_same 'copied files' 11 "$(copied | wc -l)"

reset_case 'a failed copy stops before the next copy and every reload'
sudo_fails_on=$tree/etc/udev/rules.d/70-dotfiles-uinput.rules
run apply_system_files
status=$?
[[ $status -ne 0 ]] || fail 'it exits 0'
stopped
expect_same 'copies' "$(head -n3 <<<"$copy_rows")" "$(copied)"
expect_same 'calls' 3 "$(wc -l <"$log")"
grep -q '70-dotfiles-uinput.rules was not copied' "$scratch/out" || fail 'the failed file is not named'

# failed calls, the words the warnings name, the calls that do not run as a result
expect_failed_reload() {
  reset_case "a failed reload does not stop the others: $2"
  reloads_that_fail=$1
  run apply_system_files
  status=$?
  [[ $status -eq 1 ]] || fail "it exits $status, not 1"
  stopped
  expect_same 'installed files' "$(sorted "$copy_rows")" "$(installed)"
  expect_same 'reloads' "$(grep -vxF -- "${3:-none}" <<<"$all_reloads")" "$(grep -v 'install -Dm' "$log")"
  for word in $2; do grep -q "The $word reload failed" "$scratch/out" || fail "no warning for $word"; done
  grep -q '^Skipped, installed by:' "$scratch/out" || fail 'no skip list'
}
expect_failed_reload 'udevadm control --reload' udev $'modprobe uinput\nudevadm trigger --name-match=uinput'
expect_failed_reload 'udevadm trigger --name-match=uinput' udev
expect_failed_reload 'systemctl daemon-reload' systemd
expect_failed_reload $'udevadm trigger --name-match=uinput\nsystemctl daemon-reload' 'udev systemd'

reset_case 'a module that cannot be loaded warns and system-apply succeeds'
# The real trigger fails for a node whose module is not loaded.
reloads_that_fail=$'modprobe uinput\nudevadm trigger --name-match=uinput'
run apply_system_files
finished
expect_reloads
grep -q 'uinput module.*reboot' "$scratch/out" || fail 'no warning'

reset_case 'a failed modprobe with a loaded module triggers it without a warning'
reloads_that_fail='modprobe uinput'
run apply_system_files
finished
expect_reloads
if grep -q 'uinput module' "$scratch/out"; then fail 'it warns'; fi

saved_rows=("${SYSTEM_FILES[@]}")
for table in bad 'without refresh rows'; do
  for step in apply_system_files diff_system_files; do
    reset_case "$step: a table that is $table copies and reloads nothing"
    if [[ $table == bad ]]; then SYSTEM_FILES+=('etc/../x 644 system copy system -'); else mapfile -t SYSTEM_FILES < <(printf '%s\n' "${saved_rows[@]}" | awk '$4 != "refresh"'); fi
    run "$step"
    status=$?
    [[ $status -ne 0 ]] || fail 'it exits 0'
    stopped
    expect_same 'calls' '' "$(cat "$log")"
    SYSTEM_FILES=("${saved_rows[@]}")
  done
done

reset_case 'system-diff lists what system-apply copies, without sudo'
put etc/greetd/config.toml
put usr/local/bin/yazi-root
before=$(installed)
run diff_system_files
finished
expect_same 'calls' '' "$(cat "$log")"
expect_same 'installed files' "$before" "$(installed)"
listed=$(sed -n "s#^differs: $tree/##p" "$scratch/out")
run apply_system_files
expect_same 'the diff and the copies' "$listed" "$(copied)"
run diff_system_files
grep -q 'Nothing to copy' "$scratch/out" || fail 'the diff after an apply is not empty'

case_name='the recipes'
for recipe in diff apply; do
  grep -qx "    ${recipe}_system_files" < <(grep -A6 "^system-$recipe:" "$repo_dir/justfile") || fail "system-$recipe does not run ${recipe}_system_files"
done
grep -q 'system/ /$' "$repo_dir/justfile" && fail 'the justfile still copies system/ whole'

exit $((failures > 0))
