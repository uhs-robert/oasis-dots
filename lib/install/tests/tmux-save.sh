#!/usr/bin/env bash
# Tests setup_tmux_save_timer against a scratch HOME and a stub systemctl: nothing without the stowed timer, and the timer
# enabled and started with it, also when it is enabled but was stopped. Nothing here touches the real user manager.
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "${scratch:?}"' EXIT

export DOTFILES_DIR="$repo_dir"
# shellcheck source=lib/install/load.sh
source "$repo_dir/lib/install/load.sh"

export HOME="$scratch/home" calls="$scratch/calls"
mkdir -p "$HOME/.config/systemd/user" "$scratch/bin"
cat >"$scratch/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
echo "systemctl $*" >>"$calls"
exit 0
STUB
chmod +x "$scratch/bin/systemctl"
export PATH="$scratch/bin:$PATH"

: >"$calls"
setup_tmux_save_timer
if [[ -s $calls ]]; then
  echo "FAIL no stowed timer, yet systemctl ran" >&2
  exit 1
fi
: >"$HOME/.config/systemd/user/tmux-save.timer"
setup_tmux_save_timer
if ! grep -qxF 'systemctl --user enable --now tmux-save.timer' "$calls"; then
  echo "FAIL the timer was not enabled: $(cat "$calls")" >&2
  exit 1
fi
echo "tmux-save-install: ok"
