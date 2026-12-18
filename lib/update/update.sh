#!/usr/bin/env bash
# Usage: update.sh (`just update`); pulls main into the main checkout and applies it with post-merge. Topgrade runs it.
# The pull takes the ship lock, so it cannot move the checkout under a ship-batch or post-merge that is applying it; the
# lock is released before post-merge, which takes it again itself.
set -euo pipefail

script_dir=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$script_dir" worktree list --porcelain | awk '/^worktree /{print substr($0, 10); exit}')
# shellcheck source=shared.sh
source "$script_dir/shared.sh"

die() {
  echo "update: $*" >&2
  exit 1
}

branch=$(git -C "$repo" branch --show-current)
[[ $branch == main ]] || die "the main checkout is on ${branch:-a detached HEAD}, not main; switch it back first"
take_lock "$repo" "pulling main" || die "gave up waiting for the ship-batch or post-merge running in this repository"
git -C "$repo" pull --ff-only 9>&- || die "git pull --ff-only failed (local commits or changes in the way?); fix that and rerun: just update"
release_lock
bash "$script_dir/post-merge.sh"
