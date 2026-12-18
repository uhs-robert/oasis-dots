#!/usr/bin/env bash
# Sourced by ship-batch.sh and its tests: the helpers only a batch merge needs. The ship lock, the applied record and
# the restow and rebuild helpers it shares with post-merge are in lib/update/shared.sh.

# shellcheck source=../../../lib/update/shared.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../../lib/update/shared.sh"

# Sends this script's temp files (the check log, the temporary worktree and its build) to the same disk folder the check
# runner uses, because the /tmp tmpfs fills up and fails the check with "No space left on device". The runner sweeps old
# entries; here the folder is only made. Left on TMPDIR as it was when HOME is unset or the folder cannot be made.
use_check_tmpdir() {
  local cache=${XDG_CACHE_HOME:-${HOME:+$HOME/.cache}} folder
  [[ $cache == /* ]] || return 0
  mkdir -p "$cache/dotfiles/check" || return 0
  folder=$(cd "$cache/dotfiles/check" && pwd -P) || return 0
  # An existing folder that takes no new entries would fail every later mktemp.
  [[ -w $folder && -x $folder ]] || return 0
  TMPDIR=$folder
  export TMPDIR
}

# A PR whose branch has no local worktree (pushed from a cloud session) is checked in a temporary one. The caller traps
# EXIT, INT and TERM to remove_temp_worktree, so every way out of the script removes it.
temp_worktree='' temp_repo=''
add_temp_worktree() {
  local repo=$1 ref=$2
  git -C "$repo" fetch -q origin "$ref" || return 1
  temp_worktree=$(mktemp -d) || return 1
  git -C "$repo" worktree add -q --detach "$temp_worktree" FETCH_HEAD || return 1
  temp_repo=$repo
}

remove_temp_worktree() {
  [[ -z $temp_worktree ]] || {
    git -C "$temp_repo" worktree remove --force "$temp_worktree" 2>/dev/null || true
    rm -rf "$temp_worktree"
    git -C "$temp_repo" worktree prune
    temp_worktree=''
  }
}

# Checks the branch checked out in the current directory. This is the only check a change gets, so it must be a check of
# what main will become: a branch missing commits of origin/main is refused rather than checked.
check_branch_here() {
  # The check would run on files that are not the commit that merges.
  [[ -z $(git status --porcelain) ]] || {
    echo "ship-batch: $(git branch --show-current) worktree has uncommitted changes; commit or stash them" >&2
    return 1
  }
  git fetch -q origin main || return 1
  git merge-base --is-ancestor origin/main HEAD || {
    echo "ship-batch: the branch does not contain origin/main; rebase it with rebase-branch.sh first" >&2
    return 1
  }
  lib/check.sh --changed origin/main
}
