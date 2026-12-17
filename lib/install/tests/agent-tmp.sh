#!/usr/bin/env bash
# Tests setup_agent_tmp_timer against a scratch HOME and a stub systemctl. Nothing here touches the real user manager.
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT

export DOTFILES_DIR="$repo_dir"
# shellcheck source=lib/install/load.sh
source "$repo_dir/lib/install/load.sh"

export HOME="$scratch/home" XDG_CONFIG_HOME="$scratch/home/.config" calls="$scratch/calls"
unset OPT_YES
mkdir -p "$HOME" "$scratch/bin"
cat >"$scratch/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
echo "systemctl $*" >>"$calls"
[[ ${1:-} == --user && ${2:-} == show-environment && -e $NO_MANAGER ]] && exit 1
[[ ${2:-} == is-enabled && -e $ENABLED ]] && exit 0
[[ ${2:-} == is-enabled ]] && exit 1
exit 0
STUB
chmod +x "$scratch/bin/systemctl"
export PATH="$scratch/bin:$PATH" NO_MANAGER="$scratch/no-manager" ENABLED="$scratch/enabled"

failures=0
fail() {
  printf 'FAIL %s\n' "$*" >&2
  failures=$((failures + 1))
}
unit_enable='systemctl --user enable --now systemd-tmpfiles-clean.timer'

: >"$calls"
setup_agent_tmp_timer
[[ -s $calls ]] && fail "no rule file, yet systemctl ran: $(head -n1 "$calls")"

mkdir -p "$XDG_CONFIG_HOME/user-tmpfiles.d"
: >"$XDG_CONFIG_HOME/user-tmpfiles.d/agent-tmp.conf"
: >"$calls"
setup_agent_tmp_timer
grep -qxF "$unit_enable" "$calls" || fail "the timer was not enabled: $(cat "$calls")"

: >"$ENABLED"
: >"$calls"
setup_agent_tmp_timer
grep -qF 'enable --now' "$calls" && fail "an enabled timer was enabled again"

rm -f "$ENABLED"
: >"$NO_MANAGER"
: >"$calls"
setup_agent_tmp_timer >"$scratch/out" 2>&1
grep -qF 'enable --now' "$calls" && fail "enabled without a user manager"
grep -qF 'after login' "$scratch/out" || fail "no hint to enable the timer after login"

if [[ $failures -gt 0 ]]; then
  echo "agent-tmp: $failures failed" >&2
  exit 1
fi
echo "agent-tmp: ok"
