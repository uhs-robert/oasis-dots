#!/usr/bin/env bash
# Usage: post-merge.sh (`just post-merge`); applies what changed on main since the last successful run to the live machine:
# greeter sync, restows, unit reload, crate rebuild, install migrations, Hyprland reload and the bar restart. It never
# pulls: it applies what is checked out. `just update` (update.sh) and ship-batch call it after their pull; after a plain
# `git pull`, run this; rerun it to recover from any failed step.
# The commit applied is recorded (record_applied) only once every step succeeded, so a failed or interrupted run leaves
# the record alone and the rerun covers everything since it, steps that already ran included (all are safe to repeat).
# The lock and the restow list are in shared.sh, which ship-batch sources too.
set -euo pipefail

repo=$(git -C "$(dirname "$0")" worktree list --porcelain | awk '/^worktree /{print substr($0, 10); exit}')
ipc="$HOME/.config/hypr/scripts/qs-ipc"
bars="${XDG_CACHE_HOME:-$HOME/.cache}/dotfiles/test-bars"
script_dir=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=shared.sh
source "$script_dir/shared.sh"
# shellcheck source=live-hypr.sh
source "$script_dir/live-hypr.sh"

die() {
  echo "post-merge: $*" >&2
  exit 1
}

# Agent shells often carry a stale or missing signature, and a caller cannot prefix one without the command leaving the
# owner's allow rule, so the first hyprctl use finds the live instance itself. A valid signature in the environment is kept.
hypr_checked=false
use_live_hypr() {
  $hypr_checked && return
  # Inside a shadow its own signature answers, so the fast path is skipped: reloading it and killing the owner's qs would split.
  if in_shadow_runtime || ! timeout 3 hyprctl version 9>&- >/dev/null 2>&1; then
    local live
    live=$(find_live_hypr_signature) || die "hyprctl cannot reach Hyprland (no instance answers 'hyprctl version'); $1"
    export HYPRLAND_INSTANCE_SIGNATURE=$live XDG_RUNTIME_DIR
    XDG_RUNTIME_DIR=$(owner_runtime_dir)
    echo "post-merge: HYPRLAND_INSTANCE_SIGNATURE was unset or stale; using the live instance $live" >&2
  fi
  hypr_checked=true
}

[[ $(git -C "$repo" branch --show-current) == main ]] || die "the main checkout is not on main; switch it back first"

# Held for the whole run: a hand run waits for a ship-batch (which releases its own lock before calling this), and two
# runs never restow or restart the bar at once. Commands below that can leave a daemon behind run with fd 9 closed so it
# cannot hold the lock after this run.
take_lock "$repo" "applying main" || die "gave up waiting for the ship-batch or post-merge running in this repository"

after=$(git -C "$repo" rev-parse HEAD)
before=$(applied_commit "$repo")
empty_tree=$(git -C "$repo" hash-object -t tree /dev/null)
if [[ -z $before ]]; then
  echo "post-merge: no earlier run is recorded; applying everything once"
  before=$empty_tree
elif ! base_is_ancestor "$repo" "$before" "$after"; then
  # Rewritten history or a pruned commit vouches for nothing: treat every file as changed so no step is skipped.
  echo "post-merge: ${before:0:12} is not an ancestor of main; applying everything"
  before=$empty_tree
elif [[ $before == "$after" ]]; then
  echo "post-merge: main is already applied (${after:0:12})"
  exit 0
fi

qs_dir=home/quickshell/.config/quickshell
greeter_paths="^($(greeter_qs_regex "$repo" "$qs_dir")|system/etc/greetd/(quickshell/|hyprland\.lua$)|system/usr/local/bin/qs-greeter$|lib/(install/greeter|common/greeter-files)\.sh$|lib/install/greeter-monitors\.lua$|justfile$)"
changed=$(git -C "$repo" diff --name-only "$before" "$after")
if grep -Eq "$greeter_paths" <<<"$changed"; then
  # The greeter is an optional install (install_greetd); syncing into a machine without it fails on the missing
  # destination, and that failure would keep every later run from recording success.
  if [[ ! -d ${POST_MERGE_GREETER_DIR:-/etc/greetd/quickshell} ]]; then
    echo "post-merge: greeter files changed but the greeter is not installed here; skipped"
  elif sudo -n true 2>/dev/null; then
    (cd "$repo" && just greeter-sync --install) 9>&- || die "greeter-sync failed"
    echo "post-merge: synced the greeter"
  else
    echo "post-merge: greeter files changed; run: just greeter-sync --install"
  fi
fi
# Prints how to deploy each changed file under system/ that the greeter sync above does not cover. Nothing here deploys: a merge
# must not change files of root. Called in a command substitution, so the table's names stay out of this script, and tested
# for its status, which turns off set -e: every step that can fail returns on its own.
system_deploy_hints() {
  local all_files path file apply installer mode command files=() commands=()
  local -A files_by_command=()
  # -z for any file name, and no renames: the old path of a moved file is a removed one.
  mapfile -d '' -t all_files < <(git -C "$repo" diff --no-renames --name-only -z "$before" "$after" -- system)
  wait "$!" || return 1
  for path in "${all_files[@]}"; do
    [[ $path =~ $greeter_paths ]] || files+=("${path#system/}")
  done
  ((${#files[@]} > 0)) || return 0
  # shellcheck source=/dev/null
  source "$repo/lib/common/system-files.sh" || return 1
  # Validates every row, so a field that cannot be read below means a path without a row.
  system_files apply copy >/dev/null || return 1
  for file in "${files[@]}"; do
    if ! git -C "$repo" cat-file -e "$after:system/$file" 2>/dev/null; then
      echo "post-merge: system/$file was removed from system/. The installed copy stays: /$file"
      continue
    fi
    if ! { apply=$(system_file_field "$file" apply) && installer=$(system_file_field "$file" install) && mode=$(system_file_field "$file" mode); }; then
      echo "post-merge: system/$file changed, but it has no row in lib/common/system-files.sh, so no command deploys it"
      continue
    fi
    case $apply:$installer in
    copy:* | refresh:*) command='just system-apply' ;;
    # No recipe deploys only these.
    *:root) command="sudo install -Dm$mode system/$file /$file" ;;
    *:none)
      echo "post-merge: system/$file changed: editor file, nothing to deploy"
      continue
      ;;
    *) command=$(system_installer_command "$installer") || return 1 ;;
    esac
    [[ -n ${files_by_command[$command]:-} ]] || commands+=("$command")
    files_by_command[$command]+=" system/$file"
  done
  for command in "${commands[@]}"; do echo "post-merge:${files_by_command[$command]} changed; deploy with: $command"; done
}
# A hint must not fail a run whose steps work.
if hints=$(system_deploy_hints); then
  [[ -z $hints ]] || printf '%s\n' "$hints"
else
  echo "post-merge: could not tell how to deploy the changed files under system/; run just system-diff"
fi

# Before the reloads below, which may load a script or unit the merge added. A package the merge added to the section
# this machine was installed from ([CORE], or [SERVER] for an --server install) is stowed (a conflict fails the run, like a
# restow); one added to any other section is the owner's choice, so only a hint. A stowed package is not also restowed
# (stow is safe on one that is already linked).
# Read from the manifest before the merge, so the packages it adds cannot change the answer and skip their own stow; a
# first run, whose base has no manifest, reads the merged one.
section_commit=$before
git -C "$repo" cat-file -e "$before:packages/stow.ini" 2>/dev/null || section_commit=$after
machine_section=$(stowed_section "$repo" "$section_commit")
new_stowed=()
for section in CORE OPTIONAL SERVER; do
  while IFS= read -r package; do
    [[ " ${new_stowed[*]} " != *" $package "* ]] || continue
    if [[ $section == "$machine_section" ]]; then
      [[ -d $repo/home/$package ]] || die "packages/stow.ini lists $package in [$section] but home/$package does not exist"
      (cd "$repo" && just stow "$package") 9>&- || die "stowing $package failed (a conflict?); move the conflicting files aside and run: just stow $package"
      new_stowed+=("$package")
      echo "post-merge: stowed $package (new in [$section])"
    else
      echo "post-merge: $package is new in [$section]; to link it run: just stow $package"
    fi
  done < <(packages_added_to_section "$repo" "$before" "$after" "$section")
done
while IFS= read -r package; do
  [[ " ${new_stowed[*]} " != *" $package "* ]] || continue
  (cd "$repo" && just restow "$package") 9>&- || die "restowing $package failed; run: just restow $package"
  echo "post-merge: restowed $package (files added or removed)"
done < <(packages_to_restow "$repo" "$before" "$after")
if grep -q '^home/systemd/\.config/systemd/user/' <<<"$changed"; then
  systemctl --user daemon-reload 9>&- || die "systemctl --user daemon-reload failed"
  echo "post-merge: reloaded the user units"
fi
# After the restows (the rebuild reads the stowed checkout) and before any restart, a warning in the run's output rather
# than a failure: the merge has landed either way.
rebuild_crates "$repo" "$changed"
# The wake listener is a long-running voxcmd process, so it keeps the old binary until restarted. Only after a build that
# succeeded, and only a running listener: the unit is optional, and try-restart fails outright where it is not installed.
# A failed restart dies before the record, so the rerun retries it.
if $voxcmd_rebuilt && systemctl --user is-active --quiet voxcmd-wake.service 9>&-; then
  systemctl --user try-restart voxcmd-wake.service 9>&- || die "restarting voxcmd-wake failed; run: systemctl --user try-restart voxcmd-wake"
  echo "post-merge: restarted voxcmd-wake onto the new voxcmd"
fi
# A pull that only edits files restows nothing, so a migration the merge added or changed would never run on its own. Run
# before the restart and, when the bar is restarted, again with the old bar gone: a migration that deletes an old file
# waits for a run with no bar up (see lib/install/migrate.sh), and the relaunched bar would count as one.
migrate_paths='^(lib/install/(migrate|load)\.sh|install\.sh|justfile)$'
run_migrations=false
grep -Eq "$migrate_paths" <<<"$changed" && run_migrations=true
migrate_failure='migrating failed; fix it and rerun: just post-merge (or just migrate-quickshell-state, which asks first)'
migrate() {
  $run_migrations || return 0
  (cd "$repo" && just --yes migrate-quickshell-state) 9>&- || return 1
  echo "post-merge: ran the install migrations ($1)"
}
migrate "before the bar restart" || die "$migrate_failure"
# No Hyprland socket at all means no desktop session (a TTY, SSH or topgrade run, as `just update` often is): Hyprland
# and the bar read the new config at the next login, so there is nothing to reload or restart. A socket that no instance
# answers is not this case and still fails in use_live_hypr.
desktop_session=true
compgen -G "$(owner_runtime_dir)/hypr/*/.socket.sock" >/dev/null || desktop_session=false
if ! $desktop_session; then
  echo "post-merge: no Hyprland session is running; Hyprland and the bar load the new config at the next login"
elif ! git -C "$repo" diff --quiet "$before" "$after" -- home/hypr; then
  use_live_hypr "reload Hyprland by hand: hyprctl reload"
  hyprctl reload 9>&- >/dev/null || die "hyprctl reload failed (exit $?); reload Hyprland by hand: hyprctl reload"
  errors=$(hyprctl configerrors 9>&-) || die "hyprctl configerrors failed; check the config by hand: hyprctl configerrors"
  [[ -z ${errors//[[:space:]]/} ]] || die "Hyprland config errors after reload: $errors"
fi

if $desktop_session && ! git -C "$repo" diff --quiet "$before" "$after" -- home/quickshell; then
  if pgrep -af "^qs .*-p $bars/" >/dev/null; then
    echo "post-merge: a test bar is running; restore it with the owner-test-bar skill"
  else
    # The pull just changed the bar's files, so the running bar is often mid-reload and answers nothing, or "Not ready to
    # accept queries yet.", or something else odd, for a few seconds. Only "unlocked" or "secure" settles it: any other
    # answer, "pending" while a lock engages included, is retried. A secure bar is restarted anyway: the restart sends no
    # unlock (the compositor keeps the session locked while no client holds it), and the new bar relocks because
    # Hyprland shows the lock. "pending" stays refused: Hyprland may not show that lock yet, so a restart in that window
    # could come back unlocked.
    for _ in $(seq 15); do
      state=$(timeout 3 "$ipc" call lock state 9>&- 2>/dev/null || true)
      [[ $state == unlocked || $state == secure ]] && break
      sleep 1
    done
    # The last answer is named so a false "locked" or a bar that never settled can be diagnosed afterwards. Dying here,
    # before the record, is what makes the next run retry the restart.
    case $state in
    unlocked) ;;
    secure) echo "post-merge: the screen is locked (lock state '$state'); restarting the bar, which relocks" ;;
    *) die "Quickshell changed but the lock state never settled (last answer '${state:-none}'); the bar was not restarted and main is not recorded as applied; rerun just post-merge once unlocked" ;;
    esac
    use_live_hypr "restart the bar by hand"
    # restart-bar.sh stops the bar (SIGKILL after its grace, failing when the bar survives that) and starts it again; its
    # processes run without the ship lock's descriptor so none can hold the lock after this run.
    restart_bar="$HOME/.config/hypr/scripts/restart-bar.sh"
    "$restart_bar" stop 9>&- || die "the old bar did not stop, so nothing was started; fix it and rerun: just post-merge"
    # A failure here still starts the bar first: dying with the old one stopped would leave the owner with none.
    migrate_status=0
    migrate "after stopping the bar" || migrate_status=1
    "$restart_bar" start 9>&- || die "the bar did not start; read 'qs log' and start it by hand: $restart_bar start"
    ((migrate_status == 0)) || die "$migrate_failure (the bar was restarted)"
    echo "post-merge: restarted the stowed bar"
  fi
fi

# Only now: a failure or interruption anywhere above keeps the record, so a rerun repeats the reloads and restarts.
record_applied "$repo" "$after"
echo "post-merge: applied ${after:0:12}"
