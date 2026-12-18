#!/usr/bin/env bash
# Tests setup_shadow_reap_timer against a scratch HOME and a stub systemctl: nothing without the stowed timer, a drop-in
# that points the unit at the checkout install.sh ran from, and the timer enabled once. Nothing here touches the real user manager.
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT

export DOTFILES_DIR="$repo_dir"
# shellcheck source=lib/install/load.sh
source "$repo_dir/lib/install/load.sh"
# Another clone than this one, to show the drop-in follows the variable.
DOTFILES_DIR="$scratch/clone"

export HOME="$scratch/home" calls="$scratch/calls"
mkdir -p "$HOME" "$scratch/bin"
cat >"$scratch/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
echo "systemctl $*" >>"$calls"
[[ ${2:-} == is-enabled ]] && exit 1
exit 0
STUB
chmod +x "$scratch/bin/systemctl"
export PATH="$scratch/bin:$PATH"

failures=0
fail() {
  printf 'FAIL %s\n' "$*" >&2
  failures=$((failures + 1))
}

: >"$calls"
setup_shadow_reap_timer
[[ -s $calls ]] && fail "no stowed timer, yet systemctl ran"
[[ -e $HOME/.config/systemd/user/shadow-reap.service.d ]] && fail "no stowed timer, yet a drop-in was written"

mkdir -p "$HOME/.config/systemd/user"
: >"$HOME/.config/systemd/user/shadow-reap.timer"
setup_shadow_reap_timer
dropin=$HOME/.config/systemd/user/shadow-reap.service.d/checkout.conf
grep -qxF "ExecStart=\"$DOTFILES_DIR/.claude/skills/shadow/shadow.sh\" reap" "$dropin" || fail "the drop-in does not run the checkout's script: $(cat "$dropin" 2>&1)"
grep -qxF "ConditionPathExists=$DOTFILES_DIR/.claude/skills/shadow/shadow.sh" "$dropin" || fail "the drop-in does not move the condition"
grep -qxF 'systemctl --user enable --now shadow-reap.timer' "$calls" || fail "the timer was not enabled: $(cat "$calls")"
grep -qxF 'systemctl --user daemon-reload' "$calls" || fail "no daemon-reload after writing the drop-in"

# A literal % in the checkout path is doubled, or systemd would read it as a specifier.
DOTFILES_DIR="$scratch/100%clone"
setup_shadow_reap_timer
grep -qxF "ExecStart=\"$scratch/100%%clone/.claude/skills/shadow/shadow.sh\" reap" "$dropin" || fail "ExecStart does not double the %: $(cat "$dropin")"
grep -qxF "ConditionPathExists=$scratch/100%%clone/.claude/skills/shadow/shadow.sh" "$dropin" || fail "ConditionPathExists does not double the %"

if [[ $failures -gt 0 ]]; then
  echo "shadow-reap-install: $failures failed" >&2
  exit 1
fi
echo "shadow-reap-install: ok"
