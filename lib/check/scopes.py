"""What lib/check.sh runs and which changes reach each step: tables and a few discovery globs, read by runner.py.

A scope is a folder of the repository (lib/check/README.md lists them), and a change reaches the steps of the scopes its
path falls in. Keep the tables one entry per line. A path that a step in another folder reads gets one entry naming both
scopes, ahead of its folder's rule: a file a step reads but no entry here gives its scope is a file whose edit leaves
a stale pass in place.

Patterns are fnmatch.fnmatchcase globs, where `*` crosses `/` as in a shell `case`: `lib/check/*.py` would also match
lib/check/tests/test_scopes.py, so the modules in the "all" entries below are named one by one.
"""

import fnmatch
import glob
import os
import re

from typing import NamedTuple

# The scopes, one per folder of the repository except the voxcmd ones, which split by how long their tests take. The
# crate and the integrations feed all of the voxcmd scopes, but not voxduck (voxtype's own package).
VOX_PHRASES, VOX_CLICK, VOX_DUCK, VOX_REST, VOX_RUST = "voxphrases", "voxclick", "voxduck", "voxrest", "voxrust"
# runner.py reads this to tell a suite that VOXCMD_ONLY_SECTIONS can cut short from the other steps, so the crate's
# scope VOX_RUST stays out of it.
VOXCMD_SUITE_SCOPES = (VOX_PHRASES, VOX_CLICK, VOX_REST)
VOXCMD_SUITES = " ".join(VOXCMD_SUITE_SCOPES)
VOXCMD_SUITES_AND_CRATE = VOXCMD_SUITES + " " + VOX_RUST

# The extensionless Python scripts that lib/check/steps/ruff.sh finds by shebang; test_scopes.py fails when it finds one
# that is not listed here.
RUFF_SCRIPTS = [
    "home/calendar/.local/bin/calendar-sync",
    "home/plans/.local/bin/plans",
    "home/quickshell/.config/quickshell/scripts/frame-app-corners",
    "home/quickshell/.config/quickshell/scripts/gen-style-exports",
    "home/quickshell/.config/quickshell/scripts/goldeneye-frames",
    "home/quickshell/.config/quickshell/scripts/scroll-capture",
    "home/quickshell/.config/quickshell/scripts/synth-sounds",
    "home/qutebrowser/.config/qutebrowser/convert_firefox_bookmarks_to_quickmarks",
    "home/qutebrowser/.local/share/qutebrowser/userscripts/qute-bitwarden",
    "home/voxcmd/.local/bin/voxcmd-autostop",
    "home/voxcmd/.local/share/voxcmd/firefox-tab",
    "home/voxcmd/tests/firefox-fake-host",
    "home/voxcmd/tests/firefox-profile",
    "home/voxtype/.local/bin/voxtype-duck",
    "lib/docs/gen-ipc",
    "lib/docs/gen-keybinds",
]

# What the lock skins load, on the lock and the login screen, and the walk's own scripts. The walk takes minutes, so the
# rest of the bar does not reach it, and neither does Markdown.
LOCK_WALK = "lockwalk"
LOCK_WALK_DIRS = [
    "home/quickshell/.config/quickshell/features/lock/",
    "home/quickshell/.config/quickshell/theme/",
    "home/quickshell/.config/quickshell/styles/",
    "system/etc/greetd/quickshell/",
    ".claude/skills/lock-preview/",
]
LOCK_WALK_FILES = ["lib/common/greeter-files.sh", "lib/install/greeter.sh", ".claude/skills/shadow/shadow.sh", ".claude/skills/shadow/no-x11.sh"]
LOCK_WALK_EXTENSIONS = ["qml", "js", "json", "frag", "qsb", "sh", "baseline", "ttf", "otf", "png", "svg", "wav", "ogg"]

# Every matching entry adds its scope, ahead of the PATH_SCOPES one. Any `.py` edit and each ruff script reaches ruff.
ADDITIVE_SCOPES = (
    [("*.py", "ruff")]
    + [(path, "ruff") for path in RUFF_SCRIPTS]
    + [(folder + "*." + ext, LOCK_WALK) for folder in LOCK_WALK_DIRS for ext in LOCK_WALK_EXTENSIONS]
    + [(path, LOCK_WALK) for path in LOCK_WALK_FILES]
)

# The first matching entry wins, so order matters. Its scopes (space-separated) are what a change to that path reaches;
# "all" reaches every step, and "" only the steps that always run. The final entry sends every path no rule claims to
# "all", so an unforeseen file runs everything.
PATH_SCOPES = [
    # The runner's modules also name checkscope, so check-scope and check-cache are named by their edits.
    ("lib/check.sh", "all"),
    ("lib/check/runner.py", "checkscope all"),
    ("lib/check/scopes.py", "checkscope all"),
    ("lib/check/lock.sh", "checkscope all"),
    ("justfile", "all"),
    # tests/uninstall-order.sh scans every stowed user unit, so a unit in any package reaches install. These rows come
    # before the package folders' rows, which would otherwise claim the file first.
    ("home/systemd/.config/systemd/user/voxtype-duck.service", VOX_DUCK + " install"),
    ("home/*/.config/systemd/user/*", "install"),
    (".claude/check-commands", "all"),
    # The ruff config would otherwise fall to the final "all" entry.
    ("ruff.toml", "ruff"),
    ("lib/check/steps/ruff.sh", "checkscope ruff"),
    # Markdown runs no step, ahead of every folder rule; the two tables below are generated into .md files that the
    # docs-generated step compares, so those keep it.
    ("docs/keybinds.md", "docsgen"),
    ("home/quickshell/.config/quickshell/README.md", "docsgen"),
    ("*.md", ""),
    # hypr: the Lua config and its tests. The files outside the folder that a step reads come first.
    ("lib/check/steps/lua.sh", "checkscope hypr"),
    (".luacheckrc", "hypr"),
    # The bar's input vectors run the Lua validator and the bar's, so the files either reads reach the quickshell scope.
    ("home/hypr/.config/hypr/config/input/init.lua", "hypr quickshell docsgen"),
    ("home/hypr/.config/hypr/lib/state.lua", "hypr quickshell docsgen"),
    # The greeter monitor generator (install scope) loads the session's JSON reader.
    ("home/hypr/.config/hypr/lib/json.lua", "hypr install quickshell docsgen"),
    # OUTSIDE_REFS in lib/check/steps/qml_paths.py names this file as a consumer of the bar's files.
    ("home/hypr/.config/hypr/scripts/lock-screen.sh", "hypr quickshell docsgen"),
    # home/quickshell/tests/screenshot_menu_keys.js reads this submap.
    ("home/hypr/.config/hypr/keymaps/submaps/screenshot/*", "hypr quickshell docsgen"),
    ("home/hypr/*", "hypr docsgen"),
    (".claude/skills/shadow/shadow.sh", "hypr"),
    (".claude/skills/shadow/no-x11.sh", "hypr"),
    ("demo/style-pictures.sh", "hypr"),
    # The pictures script appends to the fixture, and its test runs the result.
    ("home/quickshell/.config/quickshell/features/weather/WeatherFixture.js", "hypr quickshell"),
    ("demo/shadow-lib.sh", "hypr"),
    (".claude/skills/shadow/is-blank.sh", "hypr"),
    (".claude/skills/shadow/fake_player.py", "hypr"),
    (".claude/skills/shadow/fake_voxtype.py", "hypr"),
    ("system/etc/greetd/hyprland.lua", "hypr quickshell install"),
    ("system/etc/greetd/*.lua", "hypr quickshell"),
    ("system/etc/greetd/quickshell/*", "quickshell"),
    ("system/etc/greetd/*", "hypr"),
    ("lib/install/greeter-monitors.lua", "install hypr"),
    # quickshell: the bar, its node and runtime tests, shaders and the lock skins.
    ("lib/common/greeter-files.sh", "quickshell install skills"),
    ("lib/common/system-files.sh", "install skills"),
    ("lib/check/steps/qml_ipc.py", "checkscope docsgen"),
    ("lib/check/qml_imports.py", "checkscope quickshell docsgen"),
    ("lib/check/steps/qml_paths.py", "checkscope quickshell docsgen"),
    ("lib/check/qml-ipc.allow", "checkscope"),
    ("lib/check/qml*", "checkscope quickshell"),
    ("lib/check/steps/qml*", "checkscope quickshell"),
    ("lib/check/steps/lock-skins.sh", "checkscope quickshell"),
    ("lib/check/steps/settings-skins.sh", "checkscope quickshell"),
    ("lib/check/steps/style-exports.sh", "checkscope quickshell"),
    ("lib/check/steps/time-format.sh", "checkscope quickshell"),
    ("lib/check/steps/shaders.sh", "checkscope quickshell"),
    ("home/quickshell/.config/quickshell/scripts/frame-app-corners", "checkscope quickshell"),
    ("home/quickshell/.config/quickshell/*Ipc.qml", "docsgen quickshell"),
    # home/hypr/tests/lock-screen.sh runs this script for real, so an edit reaches hypr too.
    ("home/quickshell/.config/quickshell/scripts/lock-flag", "hypr quickshell"),
    ("home/quickshell/*", "quickshell"),
    # docsgen: the generated tables (keybinds from the keymaps under hypr, IPC from the handlers under quickshell).
    ("lib/check/steps/docs-generated.sh", "checkscope docsgen"),
    ("lib/docs/gen-keybinds", "checkscope docsgen"),
    ("lib/docs/gen-ipc", "checkscope docsgen"),
    ("lib/docs/docgen.py", "checkscope docsgen"),
    # voxcmd. The suites build and run the crate, so its sources reach all of them as well as cargo's own tests (voxrust).
    # Every row for a script or fixture under tests/ also names checkscope: test_voxcmd_suite_scopes.py reads them all
    # (#1828). Cargo-only files (*.rs, snapshots) are not read by it.
    # Snapshots, the generated goldens and the crate's test sources are read only by cargo test; the other fixtures are
    # read by both. An integration file reaches the suites, and the crate through tests/integrations.rs.
    ("lib/check/steps/voxcmd-rust.sh", "checkscope voxrust"),
    # timer.rs and run-monitors.sh are consumers OUTSIDE_REFS names, so they reach the quickshell scope too.
    ("home/voxcmd/src/timer.rs", VOXCMD_SUITES_AND_CRATE + " quickshell"),
    ("home/voxcmd/tests/run-monitors.sh", "checkscope " + VOX_CLICK + " quickshell"),
    ("home/voxcmd/src/*", VOXCMD_SUITES_AND_CRATE),
    ("home/voxcmd/Cargo.*", VOXCMD_SUITES_AND_CRATE),
    ("home/voxcmd/rustfmt.toml", VOX_RUST),
    ("home/voxcmd/tests/*.rs", VOX_RUST),
    ("home/voxcmd/tests/snapshots/*", VOX_RUST),
    ("home/voxcmd/tests/fixtures/*-goldens.tsv", "checkscope " + VOX_RUST),
    # The shell suites by what each reads (found by following their source/read lines; run.sh stands for voxcmd-click and
    # carries run-sessions, run-modes, run-sequences, run-overview and run-monitors). Ahead of the fixture catch-all below.
    ("home/voxcmd/tests/run-phrases.sh", "checkscope " + VOX_PHRASES),
    ("home/voxcmd/tests/phrases.tsv", "checkscope " + VOX_PHRASES),
    ("home/voxcmd/tests/phrase-fixtures.sh", "checkscope " + VOX_PHRASES),
    ("home/voxcmd/tests/run.sh", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/run-sessions.sh", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/run-modes.sh", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/session-harness.sh", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/run-sequences.sh", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/run-overview.sh", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/lib.sh", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/window-fixtures.sh", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/firefox-fake-host", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/run-calendar.sh", "checkscope " + VOX_REST),
    ("home/voxcmd/tests/run-wake.sh", "checkscope " + VOX_REST),
    # Every suite runs inside sandbox.sh, whose tests/bin holds the ask stubs they reach.
    ("home/voxcmd/tests/sandbox.sh", "checkscope " + VOXCMD_SUITES),
    ("home/voxcmd/tests/bin/*", "checkscope " + VOXCMD_SUITES),
    # Builds the fixture Firefox profile (places.sql, sessionstore.json) for the phrases, click and calendar suites.
    ("home/voxcmd/tests/firefox-profile", "checkscope " + VOXCMD_SUITES),
    # Run by hand (benchmark, wake sampling), by no step.
    ("home/voxcmd/tests/bench.sh", "checkscope"),
    ("home/voxcmd/tests/bench-phrases.tsv", "checkscope"),
    ("home/voxcmd/tests/wake-sample.sh", "checkscope"),
    # The wake model training recipe: run by hand on a GPU, read by no step (ruff still lints its Python).
    ("home/voxcmd/wake-train/*", ""),
    # Fixtures: phrase-fixtures.sh loads the desktop's JSON for the phrases suite, window-fixtures.sh a part of it for the
    # click suite; applications/ is the XDG_DATA_HOME both export, and calendar.sh's suite exports it too. run-wake.sh
    # reads binds.json and pw-dump.json for its run-in cases.
    ("home/voxcmd/tests/fixtures/clients.json", "checkscope " + VOX_PHRASES + " " + VOX_CLICK),
    ("home/voxcmd/tests/fixtures/binds.json", "checkscope " + VOX_PHRASES + " " + VOX_CLICK + " " + VOX_REST),
    ("home/voxcmd/tests/fixtures/applications/*", "checkscope " + VOXCMD_SUITES),
    ("home/voxcmd/tests/fixtures/firefox/live-tabs.json", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/fixtures/firefox/*", "checkscope " + VOXCMD_SUITES),
    ("home/voxcmd/tests/fixtures/monitors.json", "checkscope " + VOX_PHRASES + " " + VOX_CLICK),
    ("home/voxcmd/tests/fixtures/workspaces.json", "checkscope " + VOX_PHRASES),
    ("home/voxcmd/tests/fixtures/pw-dump.json", "checkscope " + VOX_PHRASES + " " + VOX_CLICK + " " + VOX_REST),
    ("home/voxcmd/tests/fixtures/ocr.tsv", "checkscope " + VOX_PHRASES),
    ("home/voxcmd/tests/fixtures/overview.json", "checkscope " + VOX_CLICK),
    ("home/voxcmd/tests/fixtures/monitors/*", "checkscope " + VOX_CLICK),
    # Only the crate's tests read these (no shell suite names them), except integrations/, which the click suite also reads.
    # A fixture added without a rule here falls to home/voxcmd/tests/*, which test_voxcmd_suite_scopes.py's tripwire rejects; put its row ahead of that one.
    ("home/voxcmd/tests/fixtures/monitor-places/*", "checkscope " + VOX_RUST),
    ("home/voxcmd/tests/fixtures/speech/*", "checkscope " + VOX_RUST),
    ("home/voxcmd/tests/fixtures/match/*", "checkscope " + VOX_RUST),
    ("home/voxcmd/tests/fixtures/ask/*", "checkscope " + VOX_RUST),
    ("home/voxcmd/tests/fixtures/click/*", "checkscope " + VOX_RUST),
    ("home/voxcmd/tests/fixtures/autostop-parity-goldens.json", "checkscope " + VOX_RUST),
    ("home/voxcmd/tests/fixtures/wake-scores.json", "checkscope " + VOX_RUST),
    ("home/voxcmd/tests/fixtures/wake/*", "checkscope " + VOX_RUST + " " + VOX_REST),
    ("home/voxcmd/tests/fixtures/integrations/*", "checkscope " + VOX_RUST + " " + VOX_CLICK),
    # The suites' own config for these is the sandbox's copy of the package, so a real integration reaches all of them.
    ("home/voxcmd/.config/voxcmd/integrations/*", VOXCMD_SUITES_AND_CRATE),
    # hook_cache.rs and dictation.rs read the shipped share/ files, and the crate's tests read the replacement rules.
    ("home/voxcmd/.local/share/voxcmd/*", VOXCMD_SUITES_AND_CRATE),
    ("home/voxcmd/.config/voxcmd/replacements.d/*", VOXCMD_SUITES_AND_CRATE),
    # A file under tests/ with no row above: it still runs the tripwire, which rejects it, and every suite.
    ("home/voxcmd/tests/*", "checkscope " + VOXCMD_SUITES),
    ("home/voxcmd/*", VOXCMD_SUITES),
    ("home/voxtype/.local/bin/voxtype-daemon", VOXCMD_SUITES),
    # run-wake.sh puts this directory on PATH and asserts the prompt voxcmd builds through it; no other suite runs it.
    ("home/voxtype/.local/bin/voxtype-prompt", VOX_DUCK + " " + VOX_REST),
    ("home/voxtype/*", VOX_DUCK),
    # install: the installer libraries, their tests, the packages they read, the host-side calendar script, the agent
    # launcher and the plans CLI (small packages whose own scope would cost more than it saves).
    ("lib/install/*", "install"),
    ("lib/common/*", "install"),
    ("packages/snapper.ini", "install"),
    ("packages/devtools.ini", "install"),
    ("system/etc/makepkg.conf.d/*", "install"),
    ("system/etc/udev/rules.d/*", "install"),
    ("system/etc/keyd/*", "install"),
    ("system/etc/pacman.d/hooks/*", "install"),
    ("system/etc/systemd/system/user@.service.d/*", "install"),
    ("system/usr/local/*", "install"),
    ("system/usr/lib/firefox/*", "install"),
    ("home/calendar/*", "install"),
    ("home/agents/*", "install"),
    ("home/plans/*", "install"),
    ("home/lazygit/*", "install"),
    ("home/tmux/.tmux/scripts/restore.sh", "install"),
    ("home/tmux/tests/*", "install"),
    # reveal_file.sh runs it.
    ("home/tmux/.tmux/scripts/tool.sh", "install"),
    ("home/xdg-desktop-portal/*", "install"),
    # hooks: the agent hooks, the owner-test-bar and orchestrator (reviewers) tests. skills: the ship-batch and merge-prs
    # suites, which take minutes where the hook tests take seconds.
    ("home/claude/.claude/hooks/*", "hooks"),
    ("home/claude/.claude/skills/orchestrator-handoff/*", "hooks"),
    ("home/claude/.claude/skills/orchestrator/*", "hooks"),
    ("home/claude/.claude/skills/orchestrator-status/*", "hooks"),
    ("home/claude/.claude/skills/fleet/*", "hooks"),
    ("home/claude/.claude/skills/merge-prs/*", "skills"),
    (".claude/hooks/*", "hooks"),
    (".claude/skills/owner-test-bar/*", "hooks"),
    (".claude/skills/ship-batch/*", "skills"),
    # The update scripts ship-batch calls; its suite tests them.
    ("lib/update/*", "skills"),
    # checkscope: the runner's own modules and tests.
    ("lib/check/*", "checkscope"),
    # Only the steps that always run (whitespace, conflicts, symlinks, packages, git diff) look at these, plus the
    # shell linters for the shell files among them. install.sh is not here: it reaches the install scope above.
    ("lib/*", ""),
    ("install.sh", "install"),
    ("uninstall.sh", "install"),
    ("demo/*", ""),
    ("packages/*", ""),
    ("docs/*", ""),
    ("extras/*", ""),
    ("system/*", ""),
    ("home/*", ""),
    (".claude/*", ""),
    ("LICENSE", ""),
    ("*", "all"),
]


# How long a step may run before the runner kills it and fails it: a hung step would block the check forever. Generous,
# since load makes slow steps normal; a step that needs longer sets its own timeout_secs.
DEFAULT_STEP_TIMEOUT_SECS = 30 * 60


class Step(NamedTuple):
    name: str
    # Which files the step reads (see PATH_SCOPES). Two scopes are special: "tree" steps scan the whole checkout and
    # always run; "shell" steps read the SHELL_GROUPS lists.
    scope: str
    # Run by sh in the repository root, with CHECK_LOGS (the run's temp dir, holding the shell lists) and CHECK_JOBS set.
    command: str
    # Commands that must be on PATH, else the step prints "skip: <skip_reason>" and counts as passing.
    needs: tuple = ()
    # A shell command that must succeed, else the same skip.
    probe: str = ""
    skip_reason: str = ""
    # Run one after another in a lane of their own, ahead of the rest: they are timing-sensitive.
    serial_lane: bool = False
    timeout_secs: float = DEFAULT_STEP_TIMEOUT_SECS
    # Run with HOME and the XDG dirs under a fresh temp dir, removed when the step ends (see TEMP_HOME_STEPS).
    temp_home: bool = False


REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def discovered(pattern, scope, command, name_prefix="", always_needs=(), maybe_needs=(), extra_needs=None):
    """One step per file matching pattern (relative to the repository root), named from the file: its stem with `_` as `-`,
    or for a `<dir>/run.sh` pattern the directory's name. Adding a test file that follows the convention needs no entry.
    A step needs always_needs plus those maybe_needs the file's text names, so a test is not skipped for a tool it
    never runs. extra_needs names the tools a test reaches only through a script it sources, by step name."""
    steps = []
    for path in sorted(glob.glob(os.path.join(REPO, pattern))):
        rel = os.path.relpath(path, REPO)
        parts = rel.split("/")
        stem = parts[-2] if parts[-1] == "run.sh" else os.path.splitext(parts[-1])[0]
        with open(path, errors="replace") as handle:
            text = handle.read()
        needs = tuple(always_needs) + tuple(tool for tool in maybe_needs if re.search(r"(?<![\w-])" + tool + r"(?![\w-])", text))
        name = name_prefix + stem.replace("_", "-")
        needs += tuple(tool for tool in (extra_needs or {}).get(name, ()) if tool not in needs)
        skip_reason = f"the {stem} test needs " + ", ".join(needs) if needs else ""
        steps.append(Step(name, scope, command % ("./" + rel), needs, skip_reason=skip_reason))
    return steps


VOXCMD_SKIP = "voxcmd phrases need jq and fzf"
HOOKS_SKIP = "agent hook and owner-test-bar tests need jq"

# The tools a skill's tests/run.sh needs, by skill directory; a skill not named needs none beyond bash.
SKILL_TEST_NEEDS = {
    "owner-test-bar": (("jq",), HOOKS_SKIP),
    "orchestrator": (("jq", "git"), "the orchestrator tests need jq and git"),
    "fleet": (("jq", "git", "flock"), "the fleet tests need jq, git and flock"),
}


def skill_tests():
    """One step per skill's tests/run.sh, in both skill trees, named after the skill's directory (discovered() would name
    them all `tests`). A step's scope is the one PATH_SCOPES gives the test's own path, so a skill whose files reach
    `skills` (ship-batch, merge-prs) keeps it there and the rest stay in `hooks`: a test whose path reaches no scope
    would never run under --changed, and test_scopes.py rejects that. A test not named run.sh needs its own entry."""
    steps = []
    for tree in (".claude/skills", "home/claude/.claude/skills"):
        for path in sorted(glob.glob(os.path.join(REPO, tree, "*", "tests", "run.sh"))):
            rel = os.path.relpath(path, REPO)
            skill = rel.split("/")[-3]
            scope = next((reached for pattern, reached in PATH_SCOPES if fnmatch.fnmatchcase(rel, pattern)), "")
            needs, skip_reason = SKILL_TEST_NEEDS.get(skill, ((), ""))
            steps.append(Step(skill, scope, "bash ./" + rel, needs, skip_reason=skip_reason))
    return steps


# Longest first, then the steps found by naming convention (see lib/check/README.md).
STEPS = [
    Step("voxcmd-phrases", VOX_PHRASES, "bash ./home/voxcmd/tests/run-phrases.sh", ("jq", "fzf"), skip_reason=VOXCMD_SKIP, serial_lane=True),
    Step("voxcmd-click", VOX_CLICK, "bash ./home/voxcmd/tests/run.sh", ("jq", "fzf"), skip_reason=VOXCMD_SKIP, serial_lane=True),
    Step("voxcmd-calendar", VOX_REST, "bash ./home/voxcmd/tests/run-calendar.sh", ("jq", "fzf"), skip_reason=VOXCMD_SKIP, serial_lane=True),
    Step("voxcmd-wake", VOX_REST, "bash ./home/voxcmd/tests/run-wake.sh", ("jq", "fzf"), skip_reason=VOXCMD_SKIP, serial_lane=True),
    Step("voxtype-duck", VOX_DUCK, "bash ./home/voxtype/tests/run-duck.sh", ("python3",), skip_reason="the voxtype-duck tests need python3"),
    Step("voxcmd-rust", VOX_RUST, "sh ./lib/check/steps/voxcmd-rust.sh", ("cargo",), skip_reason="the voxcmd crate needs cargo"),
    Step("check-scope", "checkscope", "bash ./lib/check/tests/scope.sh"),
    Step("check-cache", "checkscope", "python3 -B -m unittest discover -s lib/check/tests -p 'test_*.py' && bash ./lib/check/tests/lock.sh && bash ./lib/check/tests/shaders.sh && bash ./lib/check/tests/settings-skins.sh"),
    # py_compile would drop a __pycache__ into the stow package, so this parses instead.
    Step("calendar-sync-syntax", "install", "python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' ./home/calendar/.local/bin/calendar-sync"),
    Step("plans", "install", "python3 -B -m unittest discover -s home/plans/tests -p 'test_*.py'", ("git",), skip_reason="the plans tests need git"),
    Step("qmllint", "quickshell", "python3 -B ./lib/check/steps/qml.py"),
    Step("ruff", "ruff", "sh ./lib/check/steps/ruff.sh", ("ruff",), skip_reason="ruff not installed"),
    Step("shell-scope", "tree", "python3 -B -m unittest discover -s lib/check/tests -p 'test_shell_scope.py'", ("git",), skip_reason="the shell scope test needs git"),
    Step("shellcheck", "shell", 'status=0; [ ! -s "$CHECK_LOGS/plain.list" ] || xargs shellcheck <"$CHECK_LOGS/plain.list" || status=1; [ ! -s "$CHECK_LOGS/sourcing.list" ] || xargs shellcheck -x -P SCRIPTDIR <"$CHECK_LOGS/sourcing.list" || status=1; [ ! -s "$CHECK_LOGS/agent.list" ] || xargs shellcheck -x -P SCRIPTDIR <"$CHECK_LOGS/agent.list" || status=1; exit $status', ("shellcheck",), skip_reason="shellcheck not installed"),
    *skill_tests(),
    # The skill tests that are not a tests/run.sh: a second script of the same skill.
    Step("rebase-branch", "skills", "bash ./.claude/skills/ship-batch/tests/rebase_branch.sh"),
    Step("reviewers", "hooks", "bash ./home/claude/.claude/skills/orchestrator/tests/local.sh", ("jq", "git"), skip_reason="the reviewer tests need jq and git"),
    Step("shfmt", "shell", 'status=0; cat "$CHECK_LOGS/plain.fmt.list" "$CHECK_LOGS/sourcing.fmt.list" | grep . | xargs -r shfmt -i 2 -d || status=1; [ ! -s "$CHECK_LOGS/agent.fmt.list" ] || xargs shfmt -i 2 -d <"$CHECK_LOGS/agent.fmt.list" || status=1; exit $status', ("shfmt",), skip_reason="shfmt not installed"),
    Step("stylua", "hypr", "stylua --respect-ignores --check home/hypr/.config/hypr", ("stylua",), skip_reason="stylua not installed"),
    Step("luacheck", "hypr", "sh ./lib/check/steps/lua.sh"),
    Step("qml-paths", "quickshell", "python3 -B ./lib/check/steps/qml_paths.py"),
    Step("qml-layers", "quickshell", "python3 -B ./lib/check/steps/qml_layers.py"),
    Step("qml-singleton-names", "quickshell", "python3 -B ./lib/check/steps/qml_singleton_names.py"),
    Step("qml-ipc", "tree", "python3 -B ./lib/check/steps/qml_ipc.py"),
    Step("readme-links", "tree", "python3 -B ./lib/check/steps/readme_links.py"),
    # "tree" because it reads the Lua keymaps and definitions, lib/check/registry.allow and the Quickshell IpcHandlers: no
    # single scope covers them. No `needs`: a missing lua must fail the step, not skip it.
    Step("registry", "tree", "python3 -B ./lib/check/steps/registry.py"),
    # "tree" because a rename comes from either side: the settings files or the hook script they name.
    Step("agent-settings", "tree", "python3 -B ./lib/check/steps/agent_settings.py"),
    Step("lock-skins", "quickshell", "bash ./lib/check/steps/lock-skins.sh"),
    Step("lock-skin-walk", LOCK_WALK, "bash ./.claude/skills/lock-preview/skin-walk.sh", probe="command -v labwc >/dev/null && command -v Hyprland >/dev/null && command -v qs >/dev/null && command -v wtype >/dev/null && command -v grim >/dev/null && command -v jq >/dev/null", skip_reason="the skin walk needs labwc, Hyprland, qs, wtype, grim and jq", timeout_secs=900),
    Step("settings-skins", "quickshell", "bash ./lib/check/steps/settings-skins.sh"),
    Step("docs-generated", "docsgen", "sh ./lib/check/steps/docs-generated.sh", ("lua", "python3"), skip_reason="the generated table checks need lua and python3"),
    Step("style-exports", "quickshell", "sh ./lib/check/steps/style-exports.sh"),
    # A probe, not the script's own skip line, so a run without qsb records no pass that would hide a stale .qsb later.
    Step("shaders", "quickshell", "sh ./lib/check/steps/shaders.sh", probe='[ -x "${QSB-}" ] || command -v qsb >/dev/null || [ -x /usr/lib/qt6/bin/qsb ]', skip_reason="the shader check needs qsb (qt6-shadertools)"),
    Step("time-format", "quickshell", "sh ./lib/check/steps/time-format.sh"),
    # The Lua entry points in home/hypr/tests that no .sh wraps (the other .lua files there are helpers of the .sh tests).
    Step("frame-lone-flush", "hypr", "lua ./home/hypr/tests/frame_lone_flush.lua", ("lua",), skip_reason="the hypr tests need lua"),
    Step("bind-action", "hypr", "lua ./home/hypr/tests/bind_action.lua", ("lua",), skip_reason="the hypr tests need lua"),
    Step("act-lib", "hypr", "lua ./home/hypr/tests/act.lua", ("lua",), skip_reason="the hypr tests need lua"),
    Step("workspace-layout", "hypr", "lua ./home/hypr/tests/workspace_layout.lua", ("lua",), skip_reason="the hypr tests need lua"),
    Step("theme-state", "hypr", "lua ./home/hypr/tests/theme_state.lua", ("lua",), skip_reason="the hypr tests need lua"),
    Step("desertfox-generator", "hypr", "lua ./home/hypr/tests/desertfox_generator.lua", ("lua",), skip_reason="the hypr tests need lua"),
    Step("submap-hints", "hypr", "lua ./home/hypr/tests/submap_hints.lua", ("lua",), skip_reason="the hypr tests need lua"),
    Step("session-start", "hypr", "lua ./home/hypr/tests/session_start.lua", ("lua",), skip_reason="the hypr tests need lua"),
    Step("window-waits", "hypr", "lua ./home/hypr/tests/window_waits.lua", ("lua",), skip_reason="the hypr tests need lua"),
    # The real-tree action tests also run in check-cache, which a Hyprland or action-definition edit does not reach. Named
    # one by one, so a rename fails the step: a `-k` filter would select nothing and pass.
    Step("action-registry", "hypr", "PYTHONPATH=lib/check/tests python3 -B -m unittest test_registry.HeadlessLoadTest.test_the_real_tree_defines_the_lua_actions test_registry.HeadlessLoadTest.test_the_real_tree_defines_the_keyless_ipc_actions", ("lua", "python3"), skip_reason="the action registry tests need lua and python3"),
    Step("input-vectors-lua", "quickshell", "lua ./home/quickshell/tests/input_settings/run_lua.lua", ("lua",), skip_reason="the input vectors need lua"),
    Step("input-vectors-js", "quickshell", "node ./home/quickshell/tests/input_settings/run_js.js", ("node",), skip_reason="the input vectors need node"),
    Step("packages", "tree", "sh ./lib/check/steps/packages.sh"),
    Step("symlinks", "tree", "sh ./lib/check/steps/symlinks.sh"),
    Step("git-diff-check", "tree", "git diff --check HEAD"),
    Step("whitespace", "tree", "sh ./lib/check/steps/whitespace.sh"),
    Step("conflicts", "tree", "sh ./lib/check/steps/conflicts.sh"),
    Step("ignored-integrations", "tree", "sh ./lib/check/steps/ignored-integrations.sh"),
    Step("system-files", "tree", "bash ./lib/check/steps/system-files.sh"),
]
# Found by naming convention: a new test in one of these places is a step without an entry above.
STEPS += discovered("home/hypr/tests/*.sh", "hypr", "bash %s", maybe_needs=("lua", "jq"), extra_needs={"shadow-action": ("lua", "jq"), "shadow-no-x11": ("lua", "labwc", "unshare"), "shadow-player": ("python3",), "shadow-audio": ("python3", "jq"), "cursor-drag": ("lua", "python3", "jq"), "frame-exit-watch": ("lua", "flock", "waitpid")})
STEPS += discovered("home/quickshell/tests/*.js", "quickshell", "node %s", always_needs=("node",), maybe_needs=("jq",))
STEPS += discovered("home/quickshell/tests/*/run.sh", "quickshell", "bash %s", maybe_needs=("qs", "python3"))
STEPS += discovered("lib/install/tests/*.sh", "install", "bash %s", "install-", maybe_needs=("jq", "zsh", "gpg"), extra_needs={"install-greeter-stage-zsh": ("jq",)})
STEPS += discovered("home/agents/tests/*.sh", "install", "bash %s", maybe_needs=("python3",))
STEPS += discovered("home/xdg-desktop-portal/tests/*.sh", "install", "bash %s", maybe_needs=("jq",))
STEPS += discovered("home/lazygit/tests/*.sh", "install", "bash %s", always_needs=("nvim",))
STEPS += discovered("home/tmux/tests/*.sh", "install", "bash %s", "tmux-", always_needs=("tmux", "jq", "zsh", "flock", "script", "git"))
STEPS += discovered(".claude/hooks/tests/*.sh", "hooks", "bash %s", "hook-", always_needs=("jq",), maybe_needs=("tmux", "flock"))
STEPS += discovered("home/claude/.claude/hooks/tests/*.sh", "hooks", "bash %s", "hook-", always_needs=("jq",), maybe_needs=("tmux", "flock"))

# Steps that load the hypr Lua config or its tests. Loading the theme module there runs generators that write the owner's
# live theme.json, rofi colors and hypr theme.conf, so these run under a temp HOME. Every hypr-scope step gets it except the
# lints (stylua, luacheck), which load nothing. These outside the hypr scope load the same Lua and are named here:
# registry and docs-generated (the keymaps), action-registry, and check-cache (test_registry's real-tree cases).
TEMP_HOME_STEPS = {"registry", "docs-generated", "action-registry", "check-cache"}
STEPS = [
    step._replace(temp_home=True) if step.name in TEMP_HOME_STEPS or (step.scope == "hypr" and step.name not in ("stylua", "luacheck")) else step
    for step in STEPS
]

# The shell files by the group shellcheck lints them in, as shell globs (one left unmatched stays in the list as
# written). A group is linted whole when any member changes, since a member can source another.
SHELL_GROUPS = {
    "plain": [
        "install.sh",
        "uninstall.sh",
        "lib/check.sh",
        "lib/common/*.sh",
        "lib/install/*.sh",
        "lib/install/desertfox-freshness",
        "lib/install/desertfox-host",
        "lib/git-hooks/pre-commit",
        "lib/install/artcraft-update",
        "lib/install/tests/*.sh",
        "lib/install/agent-host-seed",
        # Named or by *.sh, never scripts/*: keybind-help.lua lives in the same folder.
        "home/hypr/.config/hypr/scripts/*.sh",
        "home/hypr/.config/hypr/scripts/qs-ipc",
        "home/hypr/.config/hypr/scripts/qs-picker",
        "home/hypr/.config/hypr/scripts/share-picker",
        "home/hypr/.config/hypr/scripts/state-write",
        "home/hypr/.config/hypr/scripts/tmux-layout",
        "system/usr/local/bin/*",
        "system/usr/local/sbin/*",
        "home/hypr/.local/bin/hypr-act",
        "home/topgrade/.local/bin/aur-rebuild-broken",
        "home/pkg/.local/bin/pkg",
        "home/zsh/.zsh/fzf-env.sh",
        "home/hypr/.local/bin/hypr-live",
        "home/hypr/tests/*.sh",
        "home/agents/.local/bin/agent-run",
        "home/agents/.local/bin/agent-shims",
        "home/agents/tests/*.sh",
        "home/voxcmd/tests/*.sh",
        "home/lazygit/.config/lazygit/lazygit-edit",
        "home/lazygit/tests/*.sh",
        "home/tmux/.tmux/scripts/repo-session.sh",
        "home/tmux/.tmux/scripts/open.sh",
        "home/tmux/.tmux/scripts/background.sh",
        "home/tmux/.tmux/scripts/tldr.sh",
        "home/tmux/.tmux/scripts/tpm.sh",
        "home/tmux/.tmux/scripts/restore.sh",
        "home/tmux/tests/*.sh",
        "home/xdg-desktop-portal/.config/*/yazi-wrapper.sh",
        "home/xdg-desktop-portal/tests/*.sh",
        "home/xdg-desktop-portal/.local/bin/reveal-file",
        "lib/check/*.sh",
        "lib/check/steps/*.sh",
        "lib/check/tests/*.sh",
        "home/quickshell/tests/battle_message/run.sh",
        "home/quickshell/tests/canned_weather/run.sh",
        "home/quickshell/tests/tab_rows/run.sh",
        "home/quickshell/tests/animated_looks/run.sh",
        "home/quickshell/tests/picker_list/run.sh",
        "home/quickshell/tests/power_confirm/run.sh",
    ],
    # Linted with -x, which follows `source`, so each is checked together with its libraries.
    "sourcing": [
        "demo/*.sh",
        "lib/update/*.sh",
        "home/quickshell/.config/quickshell/scripts/lib/*.sh",
        "home/quickshell/.config/quickshell/scripts/ff7-audio",
        "home/quickshell/.config/quickshell/scripts/goldeneye-audio",
        "home/quickshell/.config/quickshell/scripts/mgs2-audio",
        "home/quickshell/.config/quickshell/scripts/ocarina-audio",
    ],
}

# Tracked shell scripts that are in no SHELL_GROUPS list, each a path (or glob) with its reason, one per script so a new
# script is never excepted by accident. test_shell_scope.py fails on a shell script in neither a group nor here, and on
# an entry that matches no script. A new script goes in a group; one that cannot yet pass shellcheck and `shfmt -i 2`
# goes here. Paths under AGENT_SHELL_EXCLUDES are in no group either, so a tracked script there needs an entry too.
NOT_CLEANED_UP = "not yet cleaned up for shellcheck and shfmt"
SOURCED_BY_TMUXIFIER = "sourced by tmuxifier, has no shebang"
SHELL_EXCEPTIONS = [
    ("home/git/.config/git/filters/yazi-plugin-pins", NOT_CLEANED_UP),
    ("home/quickshell/.config/quickshell/scripts/greeter-data", NOT_CLEANED_UP),
    ("home/quickshell/.config/quickshell/scripts/lock-backdrop", NOT_CLEANED_UP),
    ("home/quickshell/.config/quickshell/scripts/lock-flag", NOT_CLEANED_UP),
    ("home/quickshell/.config/quickshell/scripts/palettes", NOT_CLEANED_UP),
    ("home/quickshell/.config/quickshell/scripts/window-cwd", NOT_CLEANED_UP),
    ("home/quickshell/tests/bar_editor/run.sh", NOT_CLEANED_UP),
    ("home/quickshell/tests/colors_preview/run.sh", NOT_CLEANED_UP),
    ("home/quickshell/tests/lockon/run.sh", NOT_CLEANED_UP),
    ("home/quickshell/tests/polled_command/run.sh", NOT_CLEANED_UP),
    ("home/quickshell/tests/polled_file/run.sh", NOT_CLEANED_UP),
    ("home/quickshell/tests/popup_after_close/run.sh", NOT_CLEANED_UP),
    ("home/quickshell/tests/restarting_stream/run.sh", NOT_CLEANED_UP),
    ("home/quickshell/tests/skin_watch_live/run.sh", NOT_CLEANED_UP),
    ("home/quickshell/tests/window_cwd/run.sh", NOT_CLEANED_UP),
    ("home/tmux/.tmux/scripts/marks.sh", NOT_CLEANED_UP),
    ("home/tmux/.tmux/scripts/scrollback.sh", NOT_CLEANED_UP),
    ("home/tmux/.tmux/scripts/tool.sh", NOT_CLEANED_UP),
    ("home/tmux/.tmux/scripts/tree-keys.sh", NOT_CLEANED_UP),
    ("home/tmux/.tmuxifier/layouts/config.session.sh", SOURCED_BY_TMUXIFIER),
    ("home/tmux/.tmuxifier/layouts/music.session.sh", SOURCED_BY_TMUXIFIER),
    ("home/tmux/.tmuxifier/layouts/system-update.session.sh", SOURCED_BY_TMUXIFIER),
    ("home/topgrade/.local/bin/update-maple-font", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/answers.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/apps.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/calendar.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/devices.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/firefox-sites.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/firefox.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/keeptabs.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/keybinds.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/keys.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/media.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/monitors.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/notifications.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/overview.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/rapid.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/recording.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/screenshot.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/sessions.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/system.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/timers.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/tmux.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.config/voxcmd/integrations/typing.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.local/share/voxcmd/hook-cache.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.local/share/voxcmd/monitor-words.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.local/share/voxcmd/spoken-position.sh", NOT_CLEANED_UP),
    ("home/voxcmd/.local/share/voxcmd/spoken-time.sh", NOT_CLEANED_UP),
    ("home/voxcmd/tests/bin/ask-stub", NOT_CLEANED_UP),
    ("home/voxcmd/tests/fixtures/ask/notify-send", NOT_CLEANED_UP),
    ("home/voxcmd/tests/fixtures/ask/pgrep", NOT_CLEANED_UP),
    ("home/voxcmd/tests/fixtures/ask/qs-ipc", NOT_CLEANED_UP),
    ("home/voxcmd/tests/fixtures/ask/qs-picker", NOT_CLEANED_UP),
    ("home/voxcmd/tests/fixtures/ask/rofi", NOT_CLEANED_UP),
    ("home/voxcmd/wake-train/dl.sh", NOT_CLEANED_UP),
    ("home/voxcmd/wake-train/dl_ami.sh", NOT_CLEANED_UP),
    ("home/voxcmd/wake-train/env.sh", NOT_CLEANED_UP),
    ("home/voxcmd/wake-train/fetch_data.sh", NOT_CLEANED_UP),
    ("home/voxcmd/wake-train/gen_all.sh", NOT_CLEANED_UP),
    ("home/voxcmd/wake-train/run.sh", NOT_CLEANED_UP),
    ("home/voxcmd/wake-train/setup_env.sh", NOT_CLEANED_UP),
    ("home/voxtype/.local/bin/voxtype-daemon", NOT_CLEANED_UP),
    ("home/voxtype/.local/bin/voxtype-prompt", NOT_CLEANED_UP),
    ("home/voxtype/tests/run-duck.sh", NOT_CLEANED_UP),
]

# The "agent" group: tracked *.sh files plus extension-less files whose first line matches AGENT_SHEBANG, under these
# roots. Symlinks are skipped (their target is linted itself). worktrees/ holds other agents' scratch copies and
# skills/synced/ is vendored.
AGENT_SHELL_ROOTS = [".claude", "home/claude/.claude"]
AGENT_SHELL_EXCLUDES = [".claude/worktrees", "home/claude/.claude/skills/synced"]
AGENT_SHEBANG = r"^#!.*[/ ](ba|da|z)?sh( |$)"


def path_scopes(path):
    """The scopes a change to path reaches, as a space-separated string: the additive scopes first, then the first
    PATH_SCOPES match's with a leading space."""
    found = " ".join(scope for pattern, scope in ADDITIVE_SCOPES if fnmatch.fnmatchcase(path, pattern))
    for pattern, reached in PATH_SCOPES:
        if fnmatch.fnmatchcase(path, pattern):
            if reached:
                found += " " + reached
            break
    return found
