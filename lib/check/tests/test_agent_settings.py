"""Tests the agent settings check (steps/agent_settings.py) on temp trees, and on the real one."""

import json
import os
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "steps"))
import agent_settings  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))


def hook(command):
    return {"hooks": {"Stop": [{"hooks": [{"type": "command", "command": command}]}]}}


class AgentSettingsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = self.tmp.name
        self.write("home/claude/.claude/hooks/good.sh", "#!/bin/sh\n", executable=True)
        self.settings(claude=hook("~/.claude/hooks/good.sh start"))

    def write(self, rel, text, executable=False):
        path = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as handle:
            handle.write(text)
        os.chmod(path, 0o755 if executable else 0o644)

    def settings(self, claude=None, project=None, codex=None):
        self.write("home/claude/.claude/settings.json", json.dumps(claude or {}))
        self.write(".claude/settings.json", json.dumps(project or {}))
        self.write("home/codex/.codex/hooks.json", json.dumps(codex or {}))

    def failures(self):
        return agent_settings.check(self.root)

    def test_a_tree_whose_scripts_exist_passes(self):
        self.assertEqual(self.failures(), [])

    def test_a_missing_script_fails(self):
        self.settings(claude=hook("~/.claude/hooks/renamed.sh"))
        self.assertTrue(any("home/claude/.claude/hooks/renamed.sh" in line for line in self.failures()), self.failures())

    def test_a_script_run_directly_must_be_executable(self):
        self.write("home/claude/.claude/hooks/plain.sh", "#!/bin/sh\n")
        self.settings(claude=hook("~/.claude/hooks/plain.sh"))
        self.assertTrue(any("not executable" in line for line in self.failures()), self.failures())

    def test_a_script_run_through_bash_need_only_exist(self):
        self.write("home/claude/.claude/statusline.sh", "echo\n")
        claude = hook("~/.claude/hooks/good.sh")
        claude["statusLine"] = {"type": "command", "command": "bash ~/.claude/statusline.sh"}
        self.settings(claude=claude)
        self.assertEqual(self.failures(), [])

    def test_the_status_line_is_checked(self):
        self.settings(claude={"statusLine": {"type": "command", "command": "bash ~/.claude/gone.sh"}})
        self.assertTrue(any("statusLine" in line and "gone.sh" in line for line in self.failures()), self.failures())

    def test_a_project_script_resolves_from_the_repository_root(self):
        self.write(".claude/hooks/mine.sh", "#!/bin/sh\n", executable=True)
        self.settings(project=hook('"$CLAUDE_PROJECT_DIR"/.claude/hooks/mine.sh'))
        self.assertEqual(self.failures(), [])
        self.settings(project=hook('"$CLAUDE_PROJECT_DIR"/.claude/hooks/other.sh'))
        self.assertTrue(any("other.sh" in line for line in self.failures()), self.failures())

    def test_an_unknown_form_fails_instead_of_being_skipped(self):
        for command in ("/home/someone/hook.sh", "$HOME/.claude/hooks/good.sh", "good.sh", "~/.local/bin/other-tool x"):
            with self.subTest(command=command):
                self.settings(claude=hook(command))
                self.assertTrue(any("form this check does not know" in line for line in self.failures()), self.failures())

    def test_invalid_json_fails(self):
        self.write("home/codex/.codex/hooks.json", "{not json")
        self.assertTrue(any("invalid JSON" in line for line in self.failures()), self.failures())

    def test_a_missing_settings_file_fails(self):
        os.remove(os.path.join(self.root, ".claude/settings.json"))
        self.assertTrue(any(".claude/settings.json: missing" in line for line in self.failures()), self.failures())

    def test_the_external_keeptabs_hook_is_not_required_in_the_repository(self):
        self.settings(codex=hook("~/.local/bin/keeptabs-hook idle codex"))
        self.assertEqual(self.failures(), [])

    def test_the_real_tree_passes(self):
        self.assertEqual(agent_settings.check(REPO), [])


if __name__ == "__main__":
    unittest.main()
