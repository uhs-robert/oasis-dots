#!/usr/bin/env python3
"""Fails an agent settings file that registers a hook or status line script the repository does not ship.

Renaming a hook script, or editing the settings that name it, leaves the other side pointing at nothing, and the agent
then just logs a failed hook. Reads home/claude/.claude/settings.json, .claude/settings.json and
home/codex/.codex/hooks.json (invalid JSON fails), and for every hook `command` and the `statusLine` command requires
the script to be a repository file:

  ~/.claude/<path>                 -> home/claude/.claude/<path>  (the stow package `claude`)
  "$CLAUDE_PROJECT_DIR"/<path>     -> <path> from the repository root

A path that climbs out of the folder its prefix maps to (`..`, a doubled slash) is not a form it knows. A file in which no
hook command is found fails, as does home/claude/.claude/settings.json without a statusLine command: a renamed `hooks`
key would otherwise leave nothing to check. A script run directly must be executable; one run through `bash` or `sh` need only exist. Any other form fails, so a
new form is never skipped silently. The permissions allow list is not read.

  python3 -B lib/check/steps/agent_settings.py [repository root]
"""

import json
import os
import shlex
import sys

sys.dont_write_bytecode = True

SETTINGS_FILES = (
    "home/claude/.claude/settings.json",
    ".claude/settings.json",
    "home/codex/.codex/hooks.json",
)
# The one file that sets a status line.
STATUS_LINE_FILES = ("home/claude/.claude/settings.json",)
INTERPRETERS = ("bash", "sh")
# Not in this repository: a symlink to bin/keeptabs-hook of the keeptabs project, which has its own repository.
EXTERNAL = {"~/.local/bin/keeptabs-hook": "installed from the keeptabs repository, not shipped here"}


def commands_in(node, where):
    """(where, command) for every `command` string under node, so a hook nested at any depth is found."""
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "command" and isinstance(value, str):
                yield where, value
            else:
                yield from commands_in(value, f"{where}.{key}")
    elif isinstance(node, list):
        for index, value in enumerate(node):
            yield from commands_in(value, f"{where}[{index}]")


def repo_path(token):
    """The repository-relative path a script token names, or None for a form that is not understood. A path that is
    absolute after the prefix (a doubled slash) or climbs out of the folder the prefix maps to is not understood either,
    since joining it to the root would pass a file outside the repository."""
    for prefix, base in (("~/.claude/", "home/claude/.claude"), ("$CLAUDE_PROJECT_DIR/", "")):
        rest = token[len(prefix):]
        if not token.startswith(prefix) or not rest or rest.startswith("/"):
            continue
        rel = os.path.normpath(os.path.join(base, rest))
        if rel == ".." or rel.startswith("../") or (base and not rel.startswith(base + "/")):
            continue
        return rel
    return None


def problem_with(root, command):
    """Why a command names no shipped script, or "" when it does."""
    try:
        words = shlex.split(command)
    except ValueError as error:
        return f"cannot parse {command!r}: {error}"
    if not words:
        return "empty command"
    through_interpreter = words[0] in INTERPRETERS and len(words) > 1
    script = words[1] if through_interpreter else words[0]
    if script in EXTERNAL:
        return ""
    rel = repo_path(script)
    if rel is None:
        return f"{script!r} is a form this check does not know (use ~/.claude/..., \"$CLAUDE_PROJECT_DIR\"/..., or add it to EXTERNAL with a reason)"
    path = os.path.join(root, rel)
    if not os.path.isfile(path):
        return f"{script} should be {rel}, which does not exist"
    if not through_interpreter and not os.access(path, os.X_OK):
        return f"{rel} is run directly but is not executable"
    return ""


def check(root):
    """The failure lines for the settings files under root."""
    failures = []
    for rel in SETTINGS_FILES:
        path = os.path.join(root, rel)
        try:
            with open(path) as handle:
                data = json.load(handle)
        except FileNotFoundError:
            failures.append(f"{rel}: missing")
            continue
        except json.JSONDecodeError as error:
            failures.append(f"{rel}: invalid JSON: {error}")
            continue
        if not isinstance(data, dict):
            failures.append(f"{rel}: not a JSON object")
            continue
        hooks = list(commands_in(data.get("hooks", {}), "hooks"))
        status_line = list(commands_in(data.get("statusLine", {}), "statusLine"))
        # A file with nothing registered would pass untouched, so a `hooks` key that is gone or renamed fails.
        if not hooks:
            failures.append(f"{rel}: no hook command found (is the `hooks` key gone or renamed?)")
        if rel in STATUS_LINE_FILES and not status_line:
            failures.append(f"{rel}: no statusLine command found")
        for where, command in hooks + status_line:
            reason = problem_with(root, command)
            if reason:
                failures.append(f"{rel}: {where}: {reason}")
    return failures


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
    failures = check(root)
    for line in failures:
        print(line)
    if failures:
        return 1
    print("ok: every registered hook and status line script exists")
    return 0


if __name__ == "__main__":
    sys.exit(main())
