#!/bin/bash
# Tests which steps `lib/check.sh --changed` picks for a change, through `check.sh --plan`, so no linter runs.
# Each case edits a scratch clone of this checkout (with the working tree's lib/check.sh, lib/check/, lib/common/ and lib/install/ on top) and reads the plan.
set -u
# A hook or an outer check can leave these pointing at another repository, or skipping steps.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE CHECK_SKIP_STEPS

repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT

git clone -q "$repo_dir" "$scratch/clone" || exit 1
cd "$scratch/clone" || exit 1
git config user.name scope-test
git config user.email scope-test@example.invalid
cp "$repo_dir"/lib/check.sh lib/
mkdir -p lib/check
cp -R "$repo_dir"/lib/check/. lib/check/
mkdir -p lib/common lib/install
cp -R "$repo_dir"/lib/common/. lib/common/
cp -R "$repo_dir"/lib/install/. lib/install/
git add -A
git commit -q --allow-empty -m 'scratch base' || exit 1

# Paths are looked up in the clone so renaming a file does not leave a case pointing at nothing; a case
# whose file is missing fails and names what it looked for.
first_tracked() {
  local found
  found=$(git ls-files -- "$1" | grep -v -e "${2:-^$}" | head -n 1)
  [ -n "$found" ] || {
    printf 'FAIL %s: no tracked file matching %s\n' "$case_name" "$1" >&2
    failures=$((failures + 1))
    return 1
  }
  printf '%s\n' "$found"
}

failures=0
case_name=''
plan_line=''
plan_lists=''
ran=''
skipped=''
requested=''

start_case() {
  case_name=$1
  git reset -q --hard HEAD
  git clean -qfdx
}

# Reads the summary line and shellcheck lists out of a plan's output.
parse_plan() {
  plan_line=$(printf '%s\n' "$1" | grep '^check:')
  plan_lists=$(printf '%s\n' "$1" | grep '^shellcheck ')
  ran=${plan_line#*; ran:}
  ran=${ran%%; skipped by scope:*}
  skipped=${plan_line#*skipped by scope:}
  skipped=${skipped%%; skipped by request:*}
  requested=${plan_line#*skipped by request:}
  [ "$requested" != "$plan_line" ] || requested=''
  read -r ran <<<"$ran"
  read -r skipped <<<"$skipped"
  read -r requested <<<"$requested"
}

# Runs the plan for the scratch change made so far.
plan() {
  # CHECK_FULL is cleared because an outer `CHECK_FULL=1 just check` would otherwise make every plan full.
  parse_plan "$(env -u CHECK_FULL "$@" sh lib/check.sh --plan --changed HEAD 2>&1)"
}

# Like plan, for a change given as a path list ($1) instead of read from git.
plan_paths() {
  local paths=$1
  shift
  parse_plan "$(printf '%s\n' "$paths" | env -u CHECK_FULL "$@" sh lib/check.sh --plan --paths-from - 2>&1)"
}

fail() {
  printf 'FAIL %s: expected %s\n  ran:%s\n  skipped by scope:%s\n' "$case_name" "$1" "$ran" "$skipped" >&2
  failures=$((failures + 1))
}

expect_ran() {
  local step
  for step in "$@"; do
    case " $ran " in
    *" $step "*) ;;
    *) fail "$step to run" ;;
    esac
  done
}

expect_skipped() {
  local step
  for step in "$@"; do
    case " $skipped " in
    *" $step "*) ;;
    *) fail "$step to be skipped" ;;
    esac
  done
}

expect_ran_exactly() {
  [ "$ran" = "$*" ] || fail "exactly:$(printf ' %s' "$@")"
}

expect_everything() {
  [ "$skipped" = none ] || fail 'nothing skipped'
  expect_ran qmllint shellcheck shfmt luacheck stylua voxcmd-click packages check-scope
}

expect_list_has() {
  printf '%s\n' "$plan_lists" | grep -Fxq "shellcheck $1: $2" || fail "shellcheck's $1 list to hold $2"
}

report() {
  local before=$failures
  "$@"
  [ "$failures" -ne "$before" ] || printf 'ok   %s\n' "$case_name"
}

case_readme() {
  start_case 'README-only change'
  echo >>README.md
  plan
  expect_ran_exactly shell-scope qml-ipc readme-links registry agent-settings packages symlinks git-diff-check whitespace conflicts ignored-integrations system-files
}

case_markdown_in_a_scope() {
  start_case 'Markdown inside a scope folder'
  echo >>home/claude/.claude/skills/merge-prs/SKILL.md
  echo >>lib/check/README.md
  echo >>home/voxcmd/.config/voxcmd/README.md
  plan
  expect_ran_exactly shell-scope qml-ipc readme-links registry agent-settings packages symlinks git-diff-check whitespace conflicts ignored-integrations system-files
}

case_markdown_a_test_reads() {
  start_case 'the Markdown file the generated-table step compares'
  echo >>docs/keybinds.md
  plan
  expect_ran docs-generated
  expect_skipped qmllint luacheck voxcmd-click
}

case_hook_edit() {
  start_case 'an agent hook'
  echo "# x" >>.claude/hooks/guard-scratch-in-checkout.sh
  plan
  expect_ran reviewers owner-test-bar fleet orchestrator shellcheck
  expect_skipped ship-batch merge-prs voxcmd-click qmllint
}

case_home_qml() {
  start_case 'QML under home/quickshell'
  local qml
  qml=$(first_tracked 'home/quickshell/*.qml') || return 0
  echo '// x' >>"$qml"
  plan
  expect_ran qmllint qml-paths qml-layers qml-singleton-names notification-markup
  expect_skipped voxcmd-phrases voxcmd-click voxcmd-calendar luacheck stylua shellcheck check-scope
}

case_shader_source() {
  start_case 'shader source'
  local frag
  frag=$(first_tracked 'home/quickshell/*.frag') || return 0
  echo '// x' >>"$frag"
  plan
  expect_ran shaders qmllint notification-markup
  expect_skipped voxcmd-click check-scope
}

case_layer_allowlist() {
  start_case 'the QML layer allowlist'
  echo '# x' >>lib/check/qml-layers.allow
  plan
  expect_ran qml-layers
  expect_skipped voxcmd-click
}

case_singleton_name_allowlist() {
  start_case 'the QML singleton-name allowlist'
  echo '# x' >>lib/check/qml-singleton-names.allow
  plan
  expect_ran qml-singleton-names
  expect_skipped voxcmd-click
}

case_outside_quickshell_consumer() {
  start_case 'a file outside the Quickshell tree that names a path in it'
  echo '# x' >>home/hypr/.config/hypr/scripts/lock-screen.sh
  plan
  expect_ran qml-paths lock-skins
  expect_skipped voxcmd-click
}

case_action_definition() {
  start_case 'an action definition under home/hypr'
  local defs
  defs=$(first_tracked 'home/hypr/.config/hypr/lib/act/defs/*.lua') || return 0
  echo '-- x' >>"$defs"
  plan
  expect_ran action-registry
  expect_skipped voxcmd-click check-cache
}

case_greeter_lua() {
  start_case 'Lua under system/etc/greetd/quickshell'
  local lua
  lua=$(first_tracked 'system/etc/greetd/quickshell/*.lua') || return 0
  echo '-- x' >>"$lua"
  plan
  expect_ran luacheck stylua qmllint
  expect_skipped voxcmd-click shellcheck
}

case_voxcmd_runner() {
  start_case 'voxcmd test runner only'
  local runner lib
  lib=$(first_tracked 'home/voxcmd/tests/lib.sh') || return 0
  runner=$(first_tracked 'home/voxcmd/tests/run-sessions.sh') || return 0
  echo '# x' >>"$runner"
  plan
  expect_ran voxcmd-click shellcheck shfmt
  expect_skipped luacheck qmllint voxcmd-phrases voxcmd-calendar voxcmd-wake
  expect_list_has plain "$runner"
  expect_list_has plain "$lib"
}

case_voxcmd_rust_source() {
  start_case 'voxcmd Rust source'
  local source
  source=$(first_tracked 'home/voxcmd/src/cli.rs') || return 0
  echo '// x' >>"$source"
  plan
  expect_ran voxcmd-rust voxcmd-click voxcmd-phrases voxcmd-calendar voxcmd-wake
  expect_skipped luacheck qmllint
}

case_voxcmd_rust_snapshot() {
  start_case 'voxcmd Rust snapshot'
  local snapshot
  snapshot=$(first_tracked 'home/voxcmd/tests/snapshots/*.snap') || return 0
  echo '# x' >>"$snapshot"
  plan
  expect_ran voxcmd-rust
  expect_skipped voxcmd-click voxcmd-phrases voxcmd-calendar voxcmd-wake
}

case_voxcmd_package_file() {
  start_case 'a voxcmd package file outside the crate'
  echo '# x' >>home/voxcmd/.stow-local-ignore
  plan
  expect_ran voxcmd-phrases voxcmd-click voxcmd-calendar voxcmd-wake
  expect_skipped voxcmd-rust voxtype-duck luacheck
}

case_voxcmd_shared_fixture() {
  start_case 'voxcmd fixture the suites read'
  echo '# x' >>home/voxcmd/tests/fixtures/ocr.tsv
  plan
  expect_ran voxcmd-phrases
  expect_skipped voxcmd-click voxcmd-calendar voxcmd-wake voxcmd-rust
}

case_voxcmd_small_suite() {
  start_case 'one small voxcmd suite'
  echo '# x' >>home/voxcmd/tests/run-calendar.sh
  plan
  expect_ran voxcmd-calendar voxcmd-wake shellcheck
  expect_skipped voxcmd-phrases voxcmd-click voxcmd-rust
}

case_deleted_sourced_helper() {
  start_case 'deleted helper another script sources'
  local helper sourcing
  helper=$(first_tracked 'home/quickshell/*/scripts/lib/*.sh') || return 0
  sourcing=$(git grep -l -F "${helper##*/}" -- 'home/quickshell/*/scripts/*' ":!$helper" | head -n 1)
  [ -n "$sourcing" ] || {
    fail "a tracked script under home/quickshell scripts that sources ${helper##*/}"
    return 0
  }
  git rm -q "$helper"
  plan
  expect_ran shellcheck
  expect_list_has sourcing "$sourcing"
}

case_unmapped_path() {
  start_case 'unmapped new top-level path'
  mkdir newdir
  echo x >newdir/file
  plan
  expect_everything
}

case_check_sh() {
  start_case 'change to lib/check.sh'
  echo '# x' >>lib/check.sh
  plan
  expect_everything
}

case_full_override() {
  start_case 'CHECK_FULL=1 with --changed'
  echo >>README.md
  plan CHECK_FULL=1
  expect_everything
}

case_check_py() {
  start_case 'change to a lib/check/ Python module'
  echo '# x' >>lib/check/runner.py
  plan
  expect_everything
}

case_check_scope_for_check_script() {
  start_case 'check-scope runs for a lib/check/ change'
  echo '# x' >>lib/check/steps/qml.py
  plan
  expect_ran check-scope
}

case_check_scope_for_own_test() {
  start_case 'check-scope runs for its own test'
  echo '# x' >>lib/check/tests/scope.sh
  plan
  expect_ran check-scope
  expect_skipped voxcmd-click qmllint
}

case_systemd_unit_reaches_install() {
  start_case 'a stowed user unit reaches the install steps'
  echo '# x' >>home/systemd/.config/systemd/user/voxcmd-wake.service
  plan
  expect_ran install-uninstall-order
  expect_skipped qmllint voxcmd-click
}

case_firefox_policy() {
  start_case 'Firefox policy installer'
  echo '# x' >>lib/install/voice.sh
  plan
  expect_ran install-firefox-policy shellcheck
  expect_skipped qmllint luacheck voxcmd-click check-scope
}

case_greeter_keyring() {
  start_case 'greetd keyring unlock installer'
  echo '# x' >>lib/install/greeter.sh
  plan
  expect_ran install-greeter-keyring install-greeter-stage-zsh shellcheck
  expect_skipped qmllint luacheck check-scope
}

case_install_loader() {
  start_case 'install library loader'
  echo '# x' >>lib/install/fonts.sh
  plan
  expect_ran install-load shellcheck
  expect_skipped qmllint luacheck check-scope
}

case_install_loader_reached_through_earlier_arms() {
  start_case 'install libraries claimed by earlier arms still reach the loader test'
  plan_paths "$(printf '%s\n' lib/install/voice.sh lib/install/greeter.sh)"
  expect_ran install-load install-firefox-policy install-greeter-keyring install-greeter-stage-zsh
  plan_paths lib/common/greeter-files.sh
  expect_ran install-load qmllint install-greeter-keyring ship-batch
}

case_paths_list() {
  start_case 'path list from stdin'
  plan_paths 'README.md'
  expect_ran_exactly shell-scope qml-ipc readme-links registry agent-settings packages symlinks git-diff-check whitespace conflicts ignored-integrations system-files
  [ "$plan_line" = "${plan_line/listed files/}" ] && fail 'the label to say listed files'
  local qml
  qml=$(first_tracked 'home/quickshell/*.qml') || return 0
  plan_paths "$qml"
  expect_ran qmllint
  expect_skipped voxcmd-click luacheck
}

case_paths_list_unclaimed_skip_voxcmd() {
  start_case 'unclaimed listed path with the voxcmd steps skipped'
  local voxcmd='voxcmd-phrases voxcmd-click voxcmd-calendar voxcmd-wake'
  plan_paths 'newdir/file' CHECK_SKIP_STEPS="$voxcmd"
  expect_ran qmllint shellcheck shfmt luacheck packages
  for step in $voxcmd; do
    case " $ran " in *" $step "*) fail "$step not to run" ;; esac
    case " $requested " in *" $step "*) ;; *) fail "$step to be listed as skipped by request" ;; esac
  done
  [ "$skipped" = none ] || fail 'nothing skipped by scope'
}

case_paths_list_deleted_script() {
  start_case 'listed path that is gone lints the shell groups'
  plan_paths 'lib/does-not-exist.sh'
  expect_ran shellcheck
}

case_skip_steps_with_changed() {
  start_case 'CHECK_SKIP_STEPS drops an in-scope step'
  echo '# x' >>lib/check/steps/qml.py
  plan CHECK_SKIP_STEPS='check-scope shfmt'
  case " $ran " in *" check-scope "* | *" shfmt "*) fail 'check-scope and shfmt not to run' ;; esac
  [ "$requested" = 'check-scope shfmt' ] || fail "requested to list check-scope shfmt, got: $requested"
}

case_only() {
  start_case '--only names the steps'
  parse_plan "$(env -u CHECK_FULL sh lib/check.sh --plan --only qmllint --only check-scope,shfmt 2>&1)"
  expect_ran_exactly check-scope qmllint shfmt
  [ "$skipped" = none ] || fail 'nothing skipped by scope'
  case $plan_line in "check: only qmllint,check-scope,shfmt; "*) ;; *) fail "the label to name the steps, got: $plan_line" ;; esac
  local qml
  qml=$(first_tracked 'home/quickshell/*.qml') || return 0
  echo '// x' >>"$qml"
  parse_plan "$(env -u CHECK_FULL sh lib/check.sh --plan --changed HEAD --only qmllint,check-scope 2>&1)"
  expect_ran_exactly qmllint
  expect_skipped check-scope
  case $plan_line in "check: only qmllint,check-scope, scoped to "*) ;; *) fail "the label to name both limits, got: $plan_line" ;; esac
  env -u CHECK_FULL sh lib/check.sh --plan --only qmllint,nope >/dev/null 2>&1
  [ $? = 2 ] || fail 'an unknown step to exit 2'
}

for case_fn in case_hook_edit case_readme case_markdown_in_a_scope case_markdown_a_test_reads case_home_qml case_layer_allowlist case_singleton_name_allowlist case_shader_source case_outside_quickshell_consumer case_greeter_lua case_action_definition case_voxcmd_runner case_voxcmd_rust_source case_voxcmd_rust_snapshot case_voxcmd_package_file case_voxcmd_shared_fixture case_voxcmd_small_suite case_deleted_sourced_helper \
  case_unmapped_path case_check_sh case_check_py case_full_override case_check_scope_for_check_script case_check_scope_for_own_test case_systemd_unit_reaches_install case_firefox_policy case_greeter_keyring case_install_loader case_install_loader_reached_through_earlier_arms \
  case_paths_list case_paths_list_unclaimed_skip_voxcmd case_paths_list_deleted_script case_skip_steps_with_changed case_only; do
  report "$case_fn"
done

[ "$failures" -eq 0 ] || exit 1
