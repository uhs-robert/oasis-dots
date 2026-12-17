"""Fails on a tracked shell script that shellcheck and shfmt never see: in no SHELL_GROUPS list and in no SHELL_EXCEPTIONS
entry. Also fails on an exception that matches no script, so the table cannot go stale.
"""

import fnmatch
import glob
import os
import re
import subprocess
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import scopes  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))


def tracked_shell_scripts():
    """Tracked *.sh files plus extension-less ones with a sh/bash/zsh shebang; symlinks are skipped, as the agent group does."""
    listed = subprocess.run(["git", "ls-files", "-z"], cwd=REPO, capture_output=True, check=True).stdout
    shebang = re.compile(scopes.AGENT_SHEBANG)
    found = []
    for raw in filter(None, listed.split(b"\0")):
        path = os.fsdecode(raw)
        full = os.path.join(REPO, path)
        if not os.path.isfile(full) or os.path.islink(full):
            continue
        name = path.rsplit("/", 1)[-1]
        if name.endswith(".sh"):
            found.append(path)
        elif "." not in name:
            with open(full, "rb") as handle:
                if shebang.search(os.fsdecode(handle.readline())):
                    found.append(path)
    return found


def in_agent_roots(path):
    return any(path.startswith(root + "/") for root in scopes.AGENT_SHELL_ROOTS)


def unlisted_shell_scripts():
    """The tracked shell scripts that no group lints: not in a SHELL_GROUPS list and not under the agent roots."""
    listed = set()
    for patterns in scopes.SHELL_GROUPS.values():
        for pattern in patterns:
            listed.update(os.path.relpath(match, REPO) for match in glob.glob(os.path.join(REPO, pattern)))
    return [path for path in tracked_shell_scripts() if path not in listed and not in_agent_roots(path)]


class ShellScopeTest(unittest.TestCase):
    def test_every_shell_script_is_linted_or_an_exception(self):
        for path in unlisted_shell_scripts():
            with self.subTest(path=path):
                self.assertTrue(
                    any(fnmatch.fnmatchcase(path, pattern) for pattern, _ in scopes.SHELL_EXCEPTIONS),
                    f"{path} is a shell script in no SHELL_GROUPS list: add it to a group in lib/check/scopes.py "
                    "(it must pass shellcheck and `shfmt -i 2`), or to SHELL_EXCEPTIONS with a reason",
                )

    def test_every_exception_matches_a_script_and_gives_a_reason(self):
        scripts = unlisted_shell_scripts()
        for pattern, reason in scopes.SHELL_EXCEPTIONS:
            with self.subTest(pattern=pattern):
                self.assertTrue(reason)
                self.assertTrue(any(fnmatch.fnmatchcase(path, pattern) for path in scripts), f"{pattern} matches no unlinted script")


if __name__ == "__main__":
    unittest.main()
