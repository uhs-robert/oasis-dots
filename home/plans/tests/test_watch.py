"""`plans watch`: the event rules on a fake clock and sleep, and the lifecycle (takeover, stop, kill) on real processes."""

import io
import json
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest

from unittest import mock

sys.dont_write_bytecode = True
PACKAGE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIBRARY = os.path.join(PACKAGE, ".local", "lib", "plans")
sys.path.insert(0, LIBRARY)
from plans import parse, store, validate, watch  # noqa: E402

for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY",
             "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_PREFIX"):
    os.environ.pop(name, None)
ENTRY = os.path.join(PACKAGE, ".local", "bin", "plans")
ME = "orch-1"
DEADLINE_SECONDS = 15
HOUR = 3600
# Runs the CLI after `setup`, a line that patches the watch module.
PATCHED = "import sys; sys.path.insert(0, {library!r}); from plans import cli, watch\n{setup}\nsys.exit(cli.main(sys.argv[1:]))"
FAST = ("--poll", "0.05", "--debounce", "0.1")


def doc_text(doc_id, owner="ov-bar-1", status="building", waiting_on="", handed_by=ME, extra=""):
    by = f"{validate.HANDED_BY}: {handed_by}\n" if handed_by else ""
    return (f'---\nid: {doc_id}\nproject: proj\nkind: feature\nstatus: {status}\nowner_session: {owner}\nrank: 10\n'
            f'depends_on: []\nwaiting_on: "{waiting_on}"\nissue: none\npr: none\nbranch: none\nupdated: "2026-11-01"\n'
            f"{by}{extra}---\n# {doc_id}\n\n## Open questions\n")


class RepoTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = temp.name
        self.files = watch.Files(self.root, "proj", ME)
        os.makedirs(self.files.directory)

    def path(self, doc_id):
        return os.path.join(self.root, ".plans", "proj", f"{doc_id}.md")

    def put_text(self, doc_id, text):
        os.makedirs(os.path.dirname(self.path(doc_id)), exist_ok=True)
        with open(self.path(doc_id), "w", encoding="utf-8") as handle:
            handle.write(text)

    def put(self, doc_id, **keys):
        self.put_text(doc_id, doc_text(doc_id, **keys))

    def remove(self, doc_id):
        os.unlink(self.path(doc_id))

    def set(self, doc_id, **changes):
        store.update(parse.load(self.path(doc_id)), changes)

    def state(self):
        with open(self.files.state, encoding="utf-8") as handle:
            return json.load(handle)["docs"]


class Script:
    """The clock and the sleep of a run. `steps` maps a second to a call, made once the clock reaches it."""

    def __init__(self, start, steps, end):
        self.start, self.now, self.end = start, start, start + end
        self.steps = sorted((start + at, call) for at, call in steps.items())

    def sleep(self, seconds):
        self.now += seconds
        while self.steps and self.steps[0][0] <= self.now:
            self.steps.pop(0)[1]()
        return self.now >= self.end


class FailingOutput(io.BytesIO):
    def flush(self):
        raise BrokenPipeError(32, "Broken pipe")


class WatchRulesTest(RepoTest):
    def setUp(self):
        super().setUp()
        self.wall = 1_700_000_000.0

    def run_watch(self, steps=None, end=600, output=None, debounce=20, parent_is_alive=lambda: True, poll=5):
        output = output or io.BytesIO()
        script = Script(self.wall, steps or {}, end)
        watcher = watch.Watcher(self.root, self.files, output=output, sleep=script.sleep, parent_is_alive=parent_is_alive,
                                clock=lambda: script.now, wall_clock=lambda: script.now, poll_seconds=poll, debounce_seconds=debounce)
        try:
            watcher.run()
        finally:
            self.ran_seconds = script.now - self.wall
            self.wall = script.now
        return output.getvalue().decode().splitlines()

    def settle(self, **keys):
        self.put("demo", **keys)
        self.assertEqual(self.run_watch(end=100), [])

    def test_ask_once_then_a_reminder_then_a_new_ask_after_a_clear(self):
        self.settle()
        ask = lambda: self.set("demo", waiting_on="owner: which colour")  # noqa: E731
        self.assertEqual(self.run_watch({30: ask}), ["ASK demo ov-bar-1: owner: which colour"])
        self.assertLess(self.ran_seconds, 90)
        self.assertEqual(self.run_watch(end=2 * HOUR - 200), [])
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: which colour (still waiting 2h)"])
        self.assertEqual(self.run_watch(end=2 * HOUR - 200), [])
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: which colour (still waiting 4h)"])
        clear = lambda: self.set("demo", waiting_on="")  # noqa: E731
        self.assertEqual(self.run_watch({30: clear, 120: ask}), ["ASK demo ov-bar-1: owner: which colour"])

    def test_the_reminder_survives_restarts_and_a_changed_question_resets_it(self):
        self.settle()
        self.set("demo", waiting_on="owner: a")
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: a"])
        for _ in range(7):
            self.assertEqual(self.run_watch(end=1000), [])
        self.set("demo", waiting_on="owner: b")
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: b"])
        self.assertEqual(self.run_watch(end=HOUR), [])

    def test_a_clock_set_back_reminds_once_and_starts_over(self):
        self.put("demo", waiting_on="owner: a")
        self.run_watch()
        self.wall -= 1000 * HOUR
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: a (still waiting 0h)"])
        self.assertEqual(self.run_watch(end=2 * HOUR - 200), [])

    def test_the_first_run_reports_each_standing_event(self):
        self.put("asks", waiting_on="owner: a")
        self.put("holds", waiting_on="ci run")
        self.put("parked", status="parked")
        self.put("calm")
        self.assertEqual(self.run_watch(), ["ASK asks ov-bar-1: owner: a", "HELD holds ov-bar-1: ci run", "BLOCKED parked ov-bar-1"])
        self.assertEqual(self.run_watch(end=HOUR), [])

    def test_held_blocked_closed_and_orphan(self):
        for doc_id in ("asks", "blocks", "closes", "dies", "finished"):
            self.put(doc_id)
        self.assertEqual(self.run_watch(end=100), [])

        def change():
            self.set("asks", waiting_on="the API quota")
            self.set("blocks", status="blocked")
            self.remove("closes")
            self.set("dies", owner_session="none")
            self.set("finished", owner_session="none", status="done")
        self.assertEqual(self.run_watch({10: change}), ["HELD asks ov-bar-1: the API quota", "BLOCKED blocks ov-bar-1",
                                                        "CLOSED closes ov-bar-1", "ORPHAN dies"])
        self.assertEqual(self.run_watch(end=HOUR), [])
        self.assertNotIn("proj/closes", self.state())

    def test_a_dead_overseer_is_an_orphan_though_no_file_changes(self):
        self.put("demo", extra=f"owner_session_id: id-a\nowner_session_pid: {os.getpid()}\n")
        alive = {"value": True}
        real = watch.liveness.owner_is_alive
        self.addCleanup(setattr, watch.liveness, "owner_is_alive", real)
        watch.liveness.owner_is_alive = lambda doc: alive["value"]
        self.assertEqual(self.run_watch({100: lambda: alive.update(value=False)}), ["ORPHAN demo"])
        self.assertEqual(parse.load(self.path("demo")).keys["owner_session"], "none")

    def test_moves_and_stages_are_silent(self):
        self.settle(waiting_on="")
        self.assertEqual(self.run_watch({30: lambda: self.set("demo", owner_session="ov-bar-2"),
                                         90: lambda: self.set("demo", status="review")}), [])
        self.assertEqual(self.state()["proj/demo"]["owner"], "ov-bar-2")
        self.remove("demo")
        self.assertEqual(self.run_watch(), ["CLOSED demo ov-bar-2"])

    def test_a_move_between_overseers_keeps_an_asked_question_silent(self):
        self.put("demo", waiting_on="owner: a")
        self.run_watch()
        self.assertEqual(self.run_watch({30: lambda: self.set("demo", owner_session="ov-bar-2")}), [])

    def test_a_release_that_is_taken_back_in_the_debounce_is_silent(self):
        self.settle()
        self.assertEqual(self.run_watch({30: lambda: self.set("demo", owner_session="none"),
                                         40: lambda: self.set("demo", owner_session="ov-bar-1")}), [])

    def test_scope(self):
        self.put("theirs", handed_by="orch-2", waiting_on="owner: a")
        self.put("unmarked", handed_by="", waiting_on="owner: b")
        self.put("mine", owner=ME, waiting_on="owner: c")
        self.put("theirs-broken", handed_by="orch-2")
        self.put_text("broken-unmarked", "no front matter")
        self.assertEqual(self.run_watch(), ["NONE"])
        self.assertEqual(self.ran_seconds, 0)

    def test_a_doc_that_leaves_the_scope_is_dropped_in_silence(self):
        self.settle()
        self.put("other")
        self.assertEqual(self.run_watch({30: lambda: self.put("demo", handed_by="orch-2")}), [])
        self.assertEqual(list(self.state()), ["proj/other"])
        self.remove("demo")
        self.assertEqual(self.run_watch(), [])
        self.put("other", handed_by="orch-2")
        self.assertEqual(self.run_watch(), ["NONE"])
        self.assertEqual(self.state(), {})

    def test_a_doc_handed_over_during_the_run_is_watched(self):
        self.settle()
        self.assertEqual(self.run_watch({30: lambda: self.put("late"), 41: lambda: self.remove("late")}),
                         ["CLOSED late none"])

    def test_first_sight_is_saved_before_the_debounce(self):
        self.put("demo")
        self.assertEqual(self.run_watch(end=1), [])
        self.remove("demo")
        self.assertEqual(self.run_watch(), ["CLOSED demo none"])

    def test_debounce_hides_a_set_then_clear(self):
        self.settle()
        self.assertEqual(self.run_watch({31: lambda: self.set("demo", waiting_on="owner: a"),
                                         41: lambda: self.set("demo", waiting_on="")}), [])

    def test_debounce_restarts_on_each_change_and_prints_one_batch(self):
        for doc_id in ("a", "b", "c"):
            self.put(doc_id)
        self.run_watch(end=100)
        steps = {10: lambda: self.set("a", waiting_on="owner: draft"), 20: lambda: self.set("a", waiting_on="owner: final"),
                 25: lambda: self.remove("b"), 30: lambda: self.set("c", status="blocked")}
        self.assertEqual(self.run_watch(steps), ["ASK a ov-bar-1: owner: final", "CLOSED b ov-bar-1", "BLOCKED c ov-bar-1"])
        self.assertEqual(self.ran_seconds, 60)

    def test_an_event_that_is_not_due_yet_waits_for_the_next_run(self):
        for doc_id in ("a", "b"):
            self.put(doc_id)
        self.run_watch(end=100)
        steps = {10: lambda: self.set("a", waiting_on="owner: x"), 45: lambda: self.set("b", waiting_on="owner: y")}
        self.assertEqual(self.run_watch(steps), ["ASK a ov-bar-1: owner: x"])
        self.assertEqual(self.run_watch(), ["ASK b ov-bar-1: owner: y"])

    def test_a_change_in_the_gap_between_runs_shows_once(self):
        self.settle()
        self.put("other")
        self.run_watch(end=100)
        self.set("demo", waiting_on="owner: a")
        self.remove("other")
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: a", "CLOSED other ov-bar-1"])
        self.assertEqual(self.run_watch(end=HOUR), [])

    def test_the_last_doc_closed_in_the_gap_is_no_none(self):
        self.settle()
        self.remove("demo")
        self.assertEqual(self.run_watch(), ["CLOSED demo ov-bar-1"])
        self.assertEqual(self.run_watch(), ["NONE"])

    def test_a_half_written_doc_is_silent(self):
        self.settle()
        whole = doc_text("demo")
        self.assertEqual(self.run_watch({30: lambda: self.put_text("demo", whole[:40]), 45: lambda: self.put_text("demo", whole)}), [])
        self.assertEqual(self.run_watch({30: lambda: self.put_text("demo", ""), 35: lambda: self.put_text("demo", whole)}, debounce=0), [])

    def test_an_unreadable_doc_is_reported_once_and_its_removal_still_closes_it(self):
        self.settle()
        unreadable = [f"UNREADABLE {self.path('demo')}"]
        self.assertEqual(self.run_watch({30: lambda: self.put_text("demo", "nothing")}), unreadable)
        self.assertEqual(self.run_watch(end=HOUR), [])
        self.assertEqual(self.run_watch({30: lambda: self.put("demo")}), [])
        self.assertEqual(self.run_watch({30: lambda: self.put_text("demo", doc_text("demo").replace("feature", "plan"))}), unreadable)
        self.remove("demo")
        self.assertEqual(self.run_watch(), ["CLOSED demo ov-bar-1"])

    def test_a_doc_first_seen_unreadable_is_in_scope_by_the_lines_that_parse(self):
        self.put("demo", extra="broken line\n")
        self.assertEqual(self.run_watch(), [f"UNREADABLE {self.path('demo')}"])

    def test_a_removed_and_re_created_doc_is_silent(self):
        self.settle()
        # Between two polls, then across one poll that finds it gone.
        self.assertEqual(self.run_watch({31: lambda: (self.remove("demo"), self.put("demo"))}), [])
        self.assertEqual(self.run_watch({31: lambda: self.remove("demo"), 38: lambda: self.put("demo")}), [])

    def test_a_doc_that_vanishes_during_the_read_skips_the_poll(self):
        self.settle()
        real, calls = watch.query.read_repo, []

        def vanish_once(root):
            calls.append(root)
            if len(calls) == 1:
                raise FileNotFoundError(2, "gone", "x")
            return real(root)
        self.addCleanup(setattr, watch.query, "read_repo", real)
        watch.query.read_repo = vanish_once
        self.assertEqual(self.run_watch(end=100), [])
        self.assertEqual(len(calls), 2)

    def test_a_write_between_the_print_and_the_save_is_reported_by_the_next_run(self):
        self.settle()
        self.set("demo", waiting_on="owner: first")
        test = self

        class WriteAfterPrint(io.BytesIO):
            def flush(self):
                test.set("demo", waiting_on="owner: second")
        self.assertEqual(self.run_watch(output=WriteAfterPrint()), ["ASK demo ov-bar-1: owner: first"])
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: second"])

    def test_events_whose_print_fails_are_reported_again(self):
        self.settle()
        self.set("demo", waiting_on="owner: a")
        with self.assertRaises(BrokenPipeError):
            self.run_watch(output=FailingOutput())
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: a"])
        self.assertEqual(self.run_watch(end=HOUR), [])

    def test_a_stop_before_the_batch_prints_nothing_and_keeps_the_event(self):
        self.put("demo", waiting_on="owner: a")
        self.assertEqual(self.run_watch(end=40), [])
        self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: a"])

    def test_a_dead_parent_ends_the_run_before_a_batch(self):
        self.put("demo", waiting_on="owner: a")
        checks = iter([True] * 9 + [False] * 5)
        self.assertEqual(self.run_watch(parent_is_alive=lambda: next(checks)), [])
        self.assertEqual(self.ran_seconds, 40)

    def test_a_broken_state_file_is_an_empty_baseline(self):
        self.settle(waiting_on="")
        self.set("demo", waiting_on="owner: a")
        good = {"version": watch.STATE_VERSION, "docs": {"proj/demo": {"status": 3}}}
        for text in ("", "{", "[]", "{}", '{"version": 9, "docs": {}}', json.dumps(good), '{"version": 1, "docs": {"x": {}}}'):
            with self.subTest(text=text):
                with open(self.files.state, "w", encoding="utf-8") as handle:
                    handle.write(text)
                stderr, sys.stderr = sys.stderr, io.StringIO()
                try:
                    self.assertEqual(self.run_watch(), ["ASK demo ov-bar-1: owner: a"])
                    self.assertIn("empty state", sys.stderr.getvalue())
                finally:
                    sys.stderr = stderr


class WatchProcessTest(RepoTest):
    def setUp(self):
        super().setUp()
        subprocess.run(["git", "init", "-q", "-b", "main", self.root], check=True)
        self.env = {key: value for key, value in os.environ.items() if not key.startswith(("CLAUDE_", "PLANS_"))}
        self.processes = []
        self.addCleanup(self.stop_all)

    def stop_all(self):
        for process in self.processes:
            if process.poll() is None:
                process.kill()
            process.communicate()

    def start(self, *args, setup=None, name=ME, timing=FAST, stdout=subprocess.PIPE):
        command = [sys.executable, "-B", "-c", PATCHED.format(library=LIBRARY, setup=setup)] if setup else [sys.executable, "-B", ENTRY]
        process = subprocess.Popen([*command, "watch", "--project", "proj", "--name", name, *timing, *args], cwd=self.root,
                                   env=self.env, stdout=stdout, stderr=subprocess.PIPE, text=True)
        self.processes.append(process)
        return process

    def wait_until(self, condition, message):
        deadline = time.monotonic() + DEADLINE_SECONDS
        while not condition():
            if time.monotonic() > deadline:
                self.fail(message)
            time.sleep(0.01)

    def wait_for_holder(self, process):
        self.wait_until(lambda: self.holder() == process.pid, f"{process.pid} took no lock; poll {process.poll()}")

    def holder(self):
        holder = watch.read_holder(self.files)
        return holder and holder[0]

    def finish(self, process, code=0):
        stdout, stderr = process.communicate(timeout=DEADLINE_SECONDS)
        self.assertEqual(process.returncode, code, stderr)
        return stdout, stderr

    def watching(self, **options):
        process = self.start(**options)
        self.wait_for_holder(process)
        return process

    def test_events_end_the_run(self):
        self.put("demo")
        process = self.watching()
        self.wait_until(lambda: self.state()["proj/demo"]["status"] if os.path.exists(self.files.state) else "", "no baseline")
        self.set("demo", waiting_on="owner: a")
        self.assertEqual(self.finish(process), ("ASK demo ov-bar-1: owner: a\n", ""))
        with open(self.files.log_path, encoding="utf-8") as handle:
            self.assertIn("ASK demo", handle.read())

    def test_none_and_bad_arguments(self):
        self.assertEqual(self.finish(self.start()), ("NONE\n", ""))
        for args in (("--poll", "0"), ("--poll", "nan"), ("--debounce", "-1"), ("--remind", "x"), ("--parent-pid", ""),
                     ("--parent-pid", "0"), ("--project", "../x"), ("--name", "a/b"), ("--name", "nodash")):
            with self.subTest(args=args):
                stdout, _ = self.finish(self.start(*args), code=2)
                self.assertEqual(stdout, "")

    def test_a_new_start_takes_over_and_leaves_one_watcher(self):
        self.put("demo")
        first = self.watching()
        second = self.watching()
        self.assertEqual(self.finish(first), ("", ""))
        self.set("demo", waiting_on="owner: a")
        self.assertEqual(self.finish(second)[0], "ASK demo ov-bar-1: owner: a\n")

    def test_two_names_run_side_by_side(self):
        self.put("demo")
        self.put("other", handed_by="orch-2")
        first = self.watching()
        self.start(name="orch-2")
        other = watch.Files(self.root, "proj", "orch-2")
        self.wait_until(lambda: watch.read_holder(other), "no second holder")
        self.assertIsNone(first.poll())

    def test_starts_at_the_same_moment_leave_one_watcher(self):
        self.put("demo")
        self.watching()
        for _ in range(3):
            for _ in range(6):
                # A busy machine runs the starters one after another, so the last one waits longer than one takeover.
                self.start(setup=f"watch.TAKEOVER_SECONDS = {DEADLINE_SECONDS}")
            self.wait_until(lambda: sum(process.poll() is None for process in self.processes) == 1, "more than one watcher runs")
            alive = next(process for process in self.processes if process.poll() is None)
            self.wait_for_holder(alive)
            for process in self.processes:
                if process is not alive:
                    self.assertEqual(self.finish(process), ("", ""))
            self.processes = [alive]
        self.set("demo", waiting_on="owner: a")
        self.assertEqual(self.finish(alive)[0], "ASK demo ov-bar-1: owner: a\n")

    def test_a_reused_pid_is_never_signalled(self):
        self.put("demo")
        bystander = subprocess.Popen(["sleep", "60"])
        self.addCleanup(bystander.wait)
        self.addCleanup(bystander.kill)
        # The lock is held, by a process whose pid file is the bystander's number from an earlier process.
        blocker = self.watching()
        os.kill(blocker.pid, signal.SIGSTOP)
        with open(self.files.pid, "w", encoding="utf-8") as handle:
            handle.write(f"{bystander.pid} {watch.process_start(bystander.pid) - 1}\n")
        contender = self.start(setup="watch.TAKEOVER_SECONDS = 0.5")
        self.assertIn("did not stop", self.finish(contender, code=1)[1])
        self.assertIsNone(bystander.poll())
        os.kill(blocker.pid, signal.SIGCONT)
        self.assertIsNone(blocker.poll())

    def test_a_stale_pid_file_without_a_lock_holder_is_ignored(self):
        self.put("demo")
        for text in ("", "junk", "1 2 3", "999999999999999999999 5", "-1 5", f"{os.getpid()} 1\n"):
            with self.subTest(text=text):
                with open(self.files.pid, "w", encoding="utf-8") as handle:
                    handle.write(text)
                process = self.watching()
                process.terminate()
                self.assertEqual(self.finish(process), ("", ""))

    def test_a_start_that_waits_for_the_pid_file_of_a_new_holder_stops_it(self):
        # The holder has the lock but writes its pid file late, so the contender first reads the old holder's.
        self.put("demo")
        with open(self.files.pid, "w", encoding="utf-8") as handle:
            handle.write("999999 1\n")
        marker = os.path.join(self.root, "locked")
        late = ("import time, os\nreal = watch.Files.replace\n"
                "def replace(self, path, text):\n"
                f"    if path == self.pid and not os.path.exists({marker!r}):\n"
                f"        open({marker!r}, 'w').close(); time.sleep(1)\n"
                "    real(self, path, text)\n"
                "watch.Files.replace = replace")
        first = self.start(setup=late)
        self.wait_until(lambda: os.path.exists(marker), "no lock")
        second = self.watching()
        self.assertEqual(self.finish(first), ("", ""))
        self.assertIsNone(second.poll())

    def test_a_holder_that_ignores_the_takeover_fails_the_new_start(self):
        self.put("demo")
        first = self.watching()
        os.kill(first.pid, signal.SIGSTOP)
        stdout, stderr = self.finish(self.start(setup="watch.TAKEOVER_SECONDS = 0.3"), code=1)
        self.assertEqual(stdout, "")
        self.assertIn("did not stop", stderr)
        os.kill(first.pid, signal.SIGCONT)
        self.assertEqual(self.finish(first), ("", ""))

    def test_stop_signals_are_silent(self):
        self.put("demo", waiting_on="owner: a")
        for number in watch.STOP_SIGNALS:
            with self.subTest(number=number):
                process = self.watching(timing=("--poll", "60"))
                process.send_signal(number)
                self.assertEqual(self.finish(process), ("", ""))

    def test_a_sigterm_during_a_state_write_waits_for_the_write(self):
        self.put("demo")
        process = self.start(setup="import os, signal\nreal = os.fsync\n"
                             "def fsync(fd):\n    os.kill(os.getpid(), signal.SIGTERM); real(fd)\nwatch.os.fsync = fsync")
        self.assertEqual(self.finish(process), ("", ""))
        self.assertIn("proj/demo", self.state())
        self.assertFalse(os.path.exists(self.files.state + ".tmp"))

    def test_a_sigterm_between_the_print_and_the_save_still_saves(self):
        self.put("demo", waiting_on="owner: a")
        process = self.start(setup="import os, signal\nreal = watch.Watcher.write_output\n"
                             "def write(self, lines):\n    real(self, lines); os.kill(os.getpid(), signal.SIGTERM)\n"
                             "watch.Watcher.write_output = write")
        self.assertEqual(self.finish(process)[0], "ASK demo ov-bar-1: owner: a\n")
        self.assertEqual(self.state()["proj/demo"]["waiting_on"], "owner: a")

    def test_a_takeover_during_the_poll_that_finds_a_batch_leaves_it_to_the_next_start(self):
        self.put("demo", waiting_on="owner: a")
        process = self.start(timing=("--poll", "0.05", "--debounce", "0"), setup=(
            "import os, signal\nreal = watch.Watcher.due_and_silent_changes\n"
            "def due_then_stop(self):\n    due = real(self); os.kill(os.getpid(), signal.SIGTERM); return due\n"
            "watch.Watcher.due_and_silent_changes = due_then_stop"))
        self.assertEqual(self.finish(process), ("", ""))
        self.assertEqual(self.finish(self.start())[0], "ASK demo ov-bar-1: owner: a\n")

    def test_a_takeover_before_none_prints_nothing(self):
        process = self.start(setup="import os, signal\nreal = watch.observe\n"
                                   "def stop_then_observe(*args):\n    os.kill(os.getpid(), signal.SIGTERM); return real(*args)\n"
                                   "watch.observe = stop_then_observe")
        self.assertEqual(self.finish(process), ("", ""))

    def test_a_kill_between_the_log_and_the_save_leaves_the_event_in_the_log(self):
        self.put("demo", waiting_on="owner: a")
        process = self.start(setup="import os, signal\nreal = watch.Files.save_state\n"
                                   "def save(self, reported):\n"
                                   "    if any(known.waiting_on for known in reported.values()): os.kill(os.getpid(), signal.SIGKILL)\n"
                                   "    real(self, reported)\n"
                                   "watch.Files.save_state = save")
        self.assertEqual(self.finish(process, code=-signal.SIGKILL)[0], "ASK demo ov-bar-1: owner: a\n")
        with open(self.files.log_path, encoding="utf-8") as handle:
            self.assertIn("ASK demo ov-bar-1: owner: a", handle.read())

    def test_a_handed_piece_that_asks_wakes_its_orchestrator_only(self):
        def plans(*args):
            subprocess.run([sys.executable, "-B", ENTRY, *args], cwd=self.root, env=self.env, check=True,
                           stdout=subprocess.DEVNULL, timeout=DEADLINE_SECONDS)
        plans("new", "proj", "demo")
        plans("claim", "demo", "--as", ME)
        self.assertEqual(self.finish(self.start()), ("NONE\n", ""))
        plans("handoff", "--to", "ov-bar-1", "demo", "--as", ME)
        process = self.watching()
        plans("claim", "demo", "--as", "ov-bar-1")
        plans("set", "demo", "waiting_on=owner: which colour")
        self.assertEqual(self.finish(process), ("ASK demo ov-bar-1: owner: which colour\n", ""))
        self.assertEqual(self.finish(self.start(name="orch-2")), ("NONE\n", ""))
        plans("set", "demo", "handed_by=orch-2")
        self.assertEqual(self.finish(self.start(name="orch-2")), ("ASK demo ov-bar-1: owner: which colour\n", ""))
        self.assertEqual(self.finish(self.start()), ("NONE\n", ""))

    def test_a_kill_between_the_temp_write_and_the_rename_keeps_the_old_state(self):
        self.put("demo")
        process = self.watching()
        self.wait_until(lambda: self.state()["proj/demo"]["status"] if os.path.exists(self.files.state) else "", "no baseline")
        process.terminate()
        self.finish(process)
        before = self.state()
        self.set("demo", waiting_on="owner: a")
        kill = ("import os, signal\nreal = os.replace\n"
                "def replace(temp, path):\n"
                "    if path.endswith('.state'): os.kill(os.getpid(), signal.SIGKILL)\n"
                "    real(temp, path)\n"
                "watch.os.replace = replace")
        self.finish(self.start(setup=kill), code=-signal.SIGKILL)
        self.assertEqual(self.state(), before)
        self.assertTrue(os.path.exists(self.files.state + ".tmp"))
        self.assertEqual(self.finish(self.start())[0], "ASK demo ov-bar-1: owner: a\n")
        self.assertFalse(os.path.exists(self.files.state + ".tmp"))

    def test_a_broken_pipe_is_an_error_and_the_event_comes_again(self):
        self.put("demo", waiting_on="owner: a")
        reader, writer = os.pipe()
        os.close(reader)
        process = self.start(stdout=writer)
        os.close(writer)
        _, stderr = self.finish(process, code=1)
        self.assertIn("Broken pipe", stderr)
        self.assertNotIn("Exception ignored", stderr)
        self.assertEqual(self.finish(self.start())[0], "ASK demo ov-bar-1: owner: a\n")

    def test_a_closed_stdout_is_an_error_and_reports_nothing(self):
        self.put("demo", waiting_on="owner: a")
        result = subprocess.run(["sh", "-c", 'exec "$@" >&-', "sh", sys.executable, "-B", ENTRY, "watch", "--project", "proj", "--name", ME, *FAST],
                                cwd=self.root, env=self.env, capture_output=True, text=True, timeout=DEADLINE_SECONDS)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertFalse(os.path.exists(self.files.state))

    def test_a_question_prints_in_an_ascii_locale(self):
        self.put("demo", waiting_on="owner: grün")
        self.env.update(LC_ALL="C", PYTHONUTF8="0", PYTHONCOERCECLOCALE="0", PYTHONIOENCODING="ascii")
        command = [sys.executable, "-B", ENTRY, "watch", "--project", "proj", "--name", ME, *FAST]
        result = subprocess.run(command, cwd=self.root, env=self.env, capture_output=True, timeout=DEADLINE_SECONDS)
        self.assertEqual(result.stdout.decode(), "ASK demo ov-bar-1: owner: grün\n", result.stderr)

    def test_a_dead_parent_at_start_exits_and_leaves_a_running_watcher_alone(self):
        self.put("demo", waiting_on="owner: a")
        parent = subprocess.Popen(["true"])
        # Unreaped, it is a zombie. Reaped, its pid is gone.
        self.wait_until(lambda: watch.process_start(parent.pid) is None, "still runs")
        running = self.watching(timing=("--poll", "60"))
        self.assertEqual(self.finish(self.start("--parent-pid", str(parent.pid))), ("", ""))
        parent.wait()
        self.assertEqual(self.finish(self.start("--parent-pid", str(parent.pid))), ("", ""))
        self.assertIsNone(running.poll())

    def test_a_reused_parent_pid_counts_as_gone(self):
        starts = iter([5, 5, 6])
        with mock.patch.object(watch, "process_start", lambda pid: next(starts)):
            parent_is_alive = watch.parent_check(100)
            self.assertEqual([parent_is_alive(), parent_is_alive()], [True, False])

    def test_the_parent_dying_ends_the_run(self):
        self.put("demo")
        parent = subprocess.Popen(["sleep", "60"])
        self.addCleanup(parent.wait)
        self.addCleanup(parent.kill)
        process = self.start("--parent-pid", str(parent.pid))
        self.wait_for_holder(process)
        self.assertIsNone(process.poll())
        parent.kill()
        self.assertEqual(self.finish(process), ("", ""))

    def test_a_worktree_watches_the_main_checkout(self):
        self.put("demo", waiting_on="owner: a")
        git = ["git", "-C", self.root, "-c", "user.name=t", "-c", "user.email=t@example.invalid"]
        subprocess.run([*git, "commit", "-q", "--allow-empty", "-m", "x"], check=True)
        subprocess.run([*git, "worktree", "add", "-q", os.path.join(self.root, "wt")], check=True)
        result = subprocess.run([sys.executable, "-B", ENTRY, "watch", "--project", "proj", "--name", ME, *FAST],
                                cwd=os.path.join(self.root, "wt"), env=self.env, capture_output=True, text=True, timeout=DEADLINE_SECONDS)
        self.assertEqual(result.stdout, "ASK demo ov-bar-1: owner: a\n", result.stderr)


if __name__ == "__main__":
    unittest.main()
