#!/usr/bin/env bash
# Tests uninstall.sh main against stub systemctl, stow, sudo, loginctl, make and udevadm in a scratch HOME: units are disabled
# before the unstow, greetd files stay while greetd is enabled, and every stowed unit with an [Install] section is in the
# disable list. Nothing here runs the real uninstall or touches the real systemd, stow, sudo or /etc.
# UNINSTALL_SH points the test at another copy of the script (used to show it failing on the old one).
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
uninstall_sh=${UNINSTALL_SH:-$repo_dir/uninstall.sh}
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT

export DOTFILES_DIR="$repo_dir"
export HOME="$scratch/home" USER=tester SHELL=/bin/sh
export XDG_CONFIG_HOME="$HOME/.config" XDG_CACHE_HOME="$HOME/.cache" XDG_STATE_HOME="$HOME/.local/state"
mkdir -p "$HOME"

stubs="$scratch/bin"
mkdir -p "$stubs"
export T_CALLS="$scratch/calls" T_ENABLED="$scratch/enabled" T_UNLINKED="$scratch/unlinked" T_FAIL_DISABLE="$scratch/fail_disable"

# Every stub logs its call. systemctl answers is-enabled from $T_ENABLED ("user:<unit>" or "sys:<unit>"); a user unit stops
# being enabled once stow ran, the way its link leaves with the unstow.
cat >"$stubs/systemctl" <<'EOF'
#!/usr/bin/env bash
scope=sys
if [[ ${1:-} == --user ]]; then scope=user; shift; fi
echo "systemctl $scope $*" >>"$T_CALLS"
case ${1:-} in
is-enabled)
  unit=${2%.service}
  grep -qxF "$scope:$unit" "$T_ENABLED" || exit 1
  if [[ $scope == user && -e $T_UNLINKED ]]; then exit 1; fi
  ;;
disable) [[ -e $T_FAIL_DISABLE ]] && exit 1 ;;
esac
exit 0
EOF
cat >"$stubs/stow" <<'EOF'
#!/usr/bin/env bash
echo "stow $*" >>"$T_CALLS"
touch "$T_UNLINKED"
# The agents package would run agent-shims from the checkout; failing it keeps that script out of the test.
[[ ${2:-} == agents ]] && exit 1
exit 0
EOF
for name in sudo loginctl make udevadm; do
  # shellcheck disable=SC2016  # the stub expands $* and $T_CALLS when it runs
  printf '#!/usr/bin/env bash\necho "%s $*" >>"$T_CALLS"\n' "$name" >"$stubs/$name"
done
chmod +x "$stubs"/*
export PATH="$stubs:$PATH"

failures=0
case_name=''
fail() {
  printf 'FAIL %s: %s\n' "$case_name" "$*" >&2
  failures=$((failures + 1))
}
called() { grep -qF -- "$1" "$T_CALLS"; }
line_of() { grep -nF -- "$1" "$T_CALLS" | head -n1 | cut -d: -f1; }

# Runs main with the given flags in a subshell. require_arch is faked so the test also runs off Arch.
run_uninstall() {
  : >"$T_CALLS"
  rm -f "$T_UNLINKED"
  (
    # shellcheck disable=SC1090
    source "$uninstall_sh"
    # shellcheck disable=SC2329,SC2034  # main calls it; DISTRO is read by main
    require_arch() { DISTRO=arch; }
    if [[ -n ${T_WITHOUT_WORD:-} ]]; then mapfile -t SYSTEM_FILES < <(printf '%s\n' "${SYSTEM_FILES[@]}" | awk -v word="$T_WITHOUT_WORD" '$5 != word'); fi
    if [[ -n ${T_EXTRA_ROW:-} ]]; then SYSTEM_FILES+=("$T_EXTRA_ROW"); fi
    main "$@"
  ) >"$scratch/out" 2>&1 </dev/null
}

all_enabled=(user:voxtype user:voxtype-duck user:voxcmd-wake user:plans-serve user:calendar-sync.timer user:plans-backup.timer user:shadow-reap.timer user:tmux-save.timer
  user:systemd-tmpfiles-clean.timer user:syncthing sys:paccache.timer)
units=(voxtype voxtype-duck voxcmd-wake plans-serve calendar-sync.timer plans-backup.timer shadow-reap.timer tmux-save.timer systemd-tmpfiles-clean.timer)

case_name='units are disabled before the unstow and the user manager reloads after it'
printf '%s\n' "${all_enabled[@]}" >"$T_ENABLED"
mkdir -p "$XDG_CONFIG_HOME/systemd/user/plans-serve.service.d"
: >"$XDG_CONFIG_HOME/systemd/user/plans-serve.service.d/agent-host.conf"
run_uninstall -y || fail "main exited non-zero: $(tail -n3 "$scratch/out")"
first_stow=$(line_of 'stow -D')
last_stow=$(grep -nF 'stow -D' "$T_CALLS" | tail -n1 | cut -d: -f1)
[[ -n $first_stow ]] || fail 'stow -D was never called'
for unit in "${units[@]}"; do
  n=$(line_of "systemctl user disable --now $unit")
  if [[ -z $n ]]; then fail "$unit was not disabled"; elif [[ -n $first_stow ]] && ! ((n < first_stow)); then fail "$unit is disabled after the first stow -D"; fi
done
reload=$(grep -nF 'systemctl user daemon-reload' "$T_CALLS" | tail -n1 | cut -d: -f1)
if [[ -z $reload ]]; then fail 'the user manager is not reloaded'; elif [[ -n $last_stow ]] && ! ((reload > last_stow)); then fail 'the user manager reloads before the unstow ends'; fi
called 'sudo systemctl disable --now paccache.timer' || fail 'paccache.timer was not offered'
called 'systemctl user disable --now syncthing.service' || fail 'Syncthing was not offered'
called 'loginctl disable-linger tester' || fail 'linger was not offered with the agent-host drop-in'
called 'sudo rm -f /etc/makepkg.conf.d/oasis.conf' || grep -q '/etc/makepkg.conf.d/oasis.conf not found' "$scratch/out" || fail 'the makepkg drop-in is not on the removal list'
called 'sudo rmdir /usr/share/oasis-dots' || fail '/usr/share/oasis-dots gets no rmdir'
grep -q 'sudo systemctl disable --now tailscaled' "$scratch/out" || fail 'the manual steps do not list tailscaled'
# shellcheck disable=SC2016  # the steps print a literal "$USER"
grep -qF 'sudo gpasswd -d "$USER" input' "$scratch/out" || fail 'the manual steps do not list the input group'
grep -qF '/etc/pacman.conf' "$scratch/out" || fail 'the manual steps do not list pacman.conf'
grep -qF '/etc/pam.d/greetd' "$scratch/out" || fail 'the manual steps do not list the PAM lines'

case_name='the voxtype GPU files are removed, a dotfiles symlink is left to the unstow'
gpu_dir="$XDG_CONFIG_HOME/systemd/user/voxtype.service.d"
mkdir -p "$gpu_dir" "$XDG_STATE_HOME/voxtype"
: >"$gpu_dir/gpu.conf"
: >"$XDG_STATE_HOME/voxtype/gpu.env"
run_uninstall -y || fail 'main exited non-zero'
[[ -e $gpu_dir/gpu.conf ]] && fail 'gpu.conf is left behind'
[[ -e $XDG_STATE_HOME/voxtype/gpu.env ]] && fail 'gpu.env is left behind'
: >"$scratch/target"
ln -s "$scratch/target" "$gpu_dir/gpu.conf"
run_uninstall -y || fail 'main exited non-zero'
[[ -L $gpu_dir/gpu.conf ]] || fail 'a gpu.conf symlink was removed'
rm -rf "$XDG_CONFIG_HOME/systemd"

case_name='the shadow reap drop-in install.sh wrote is removed'
reap_dir="$XDG_CONFIG_HOME/systemd/user/shadow-reap.service.d"
mkdir -p "$reap_dir"
: >"$reap_dir/checkout.conf"
run_uninstall -y || fail 'main exited non-zero'
[[ -e $reap_dir/checkout.conf ]] && fail 'the shadow reap drop-in is left behind'
rm -rf "$XDG_CONFIG_HOME/systemd"
# The stow target is ~, so the drop-in sits under $HOME/.config even when XDG_CONFIG_HOME names another folder.
reap_dir="$HOME/.config/systemd/user/shadow-reap.service.d"
mkdir -p "$reap_dir"
: >"$reap_dir/checkout.conf"
saved_config_home=$XDG_CONFIG_HOME
XDG_CONFIG_HOME="$scratch/elsewhere"
run_uninstall -y || fail 'main exited non-zero'
XDG_CONFIG_HOME=$saved_config_home
[[ -e $reap_dir/checkout.conf ]] && fail 'the shadow reap drop-in under HOME is left behind when XDG_CONFIG_HOME differs'
rm -rf "$HOME/.config/systemd"

case_name='a "no" to every prompt still reaches the unstow'
printf '%s\n' "${all_enabled[@]}" >"$T_ENABLED"
mkdir -p "$XDG_CACHE_HOME/calendar"
# A real zsh makes revert_shell prompt too.
zsh_path=$(command -v zsh || true)
# Not run inside `||`: that would switch off the set -e the subshell is meant to test.
SHELL=${zsh_path:-/bin/sh} run_uninstall
status=$?
[[ $status -eq 0 ]] || fail "a no ended the run: exit $status, $(tail -n3 "$scratch/out")"
for prompt in 'Remove repo links' 'Remove installed system files' 'Remove root symlinks' 'Done!'; do
  grep -qF "$prompt" "$scratch/out" || fail "a step after a no did not run: $prompt"
done
if [[ -n $zsh_path ]]; then grep -qF 'Revert default shell' "$scratch/out" || fail 'revert_shell did not run after a no'; fi
called 'stow -D' || fail 'the unstow did not run after a no'
[[ -d $XDG_CACHE_HOME/calendar ]] || fail 'the calendar cache was removed on a no'
called 'disable --now' && fail 'a unit was disabled on a no'

case_name='no linger offer without the agent-host drop-in'
rm -rf "$XDG_CONFIG_HOME/systemd"
run_uninstall -y || fail 'main exited non-zero'
called 'loginctl' && fail 'linger was touched on a machine that is no agent host'

case_name='units that are not installed do not abort the run'
printf 'user:voxtype\n' >"$T_ENABLED"
run_uninstall -y || fail "main exited non-zero: $(tail -n3 "$scratch/out")"
called 'systemctl user disable --now voxtype' || fail 'the one enabled unit was not disabled'
called 'disable --now voxcmd-wake' && fail 'a unit that is not enabled was disabled'
grep -q 'Done!' "$scratch/out" || fail 'the run did not finish'

case_name='a failed disable warns and the run goes on'
printf '%s\n' "${all_enabled[@]}" >"$T_ENABLED"
touch "$T_FAIL_DISABLE"
run_uninstall -y || fail 'main exited non-zero'
rm -f "$T_FAIL_DISABLE"
grep -q 'Done!' "$scratch/out" || fail 'the run did not finish'
grep -q 'Could not disable voxtype' "$scratch/out" || fail 'a failed disable is not reported'

case_name='--no-services disables nothing'
printf '%s\n' "${all_enabled[@]}" >"$T_ENABLED"
run_uninstall -y --no-services || fail 'main exited non-zero'
called 'disable' && fail 'a disable ran under --no-services'
called 'stow -D' || fail 'the unstow did not run under --no-services'

# The greeter files are matched by the output, since the script tests the real /etc and a missing file prints "not found".
case_name='greetd files stay while greetd is enabled'
printf 'sys:greetd\n' >"$T_ENABLED"
run_uninstall -y --no-services || fail 'main exited non-zero'
grep -q 'greetd is still enabled' "$scratch/out" || fail 'no warning that greetd is still enabled'
grep -qE '/etc/greetd/config.toml|/etc/greetd/.luarc.json|Removed /var/lib/qs-greeter|/var/lib/qs-greeter not found|/etc/vtrgb-oasis (not found|kept)|Removed /etc/vtrgb' "$scratch/out" && fail 'a greeter file was handled while greetd is enabled'
called 'sudo rm -f /etc/greetd' && fail 'a greetd file was removed'
called 'sudo mv /etc/greetd' && fail 'greetd hyprland.lua was swapped'

case_name='greetd files go once greetd is off'
: >"$T_ENABLED"
run_uninstall -y --no-services || fail 'main exited non-zero'
grep -q 'greetd is still enabled' "$scratch/out" && fail 'a warning about greetd although it is off'
grep -q '/etc/greetd/.luarc.json' "$scratch/out" || fail '.luarc.json is not handled once greetd is off'
grep -q '/etc/greetd/config.toml' "$scratch/out" || fail 'config.toml is not handled once greetd is off'

called 'sudo rm -f /etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules' || grep -q '/etc/udev/rules.d/99-ignore-usb-audio-media-keys.rules not found' "$scratch/out" || fail 'the JMTek rule is not on the removal list'

case_name='a bad system-files row ends the run before any change'
printf '%s\n' "${all_enabled[@]}" >"$T_ENABLED"
# Not run inside `if` or `||`: that would switch off the set -e the subshell is meant to test.
T_EXTRA_ROW='etc/../home 644 system copy system -' run_uninstall -y
status=$?
[[ $status -ne 0 ]] || fail 'the run went on'
[[ -s $T_CALLS ]] && fail "commands ran: $(head -n3 "$T_CALLS")"
T_EXTRA_ROW='etc/../home 644 system copy system -' run_uninstall -y --no-system-files || fail '--no-system-files reads the table'

for word in greeter system root; do
  case_name="a table without uninstall=$word rows ends the run before any change"
  # Not in `if` or `||`, for the set -e as above.
  T_WITHOUT_WORD=$word run_uninstall -y
  status=$?
  [[ $status -ne 0 ]] || fail 'the run went on'
  grep -q "has no uninstall=$word row" "$scratch/out" || fail "the missing word is not named: $(tail -n1 "$scratch/out")"
  [[ -s $T_CALLS ]] && fail "commands ran: $(head -n1 "$T_CALLS")"
done
T_WITHOUT_WORD=root run_uninstall -y --no-system-files || fail '--no-system-files reads the table'

case_name='every stowed unit with an [Install] section is in the disable list'
listed=$(
  # shellcheck disable=SC1090
  source "$uninstall_sh" 2>/dev/null
  printf '%s\n' "${USER_UNITS_TO_DISABLE[@]}"
)
[[ -n $listed ]] || fail 'uninstall.sh has no USER_UNITS_TO_DISABLE list'
scanned=0
for f in "$repo_dir"/home/*/.config/systemd/user/*.service "$repo_dir"/home/*/.config/systemd/user/*.timer; do
  [[ -f $f ]] || continue
  grep -qE '^(WantedBy|RequiredBy)=' "$f" || continue
  scanned=$((scanned + 1))
  unit=$(basename "$f")
  unit=${unit%.service}
  grep -qxF -- "$unit" <<<"$listed" || fail "${f#"$repo_dir"/} is enabled by its [Install] section but uninstall.sh never disables it"
done
[[ $scanned -gt 0 ]] || fail 'the scan found no stowed unit with an [Install] section'

exit $((failures > 0))
