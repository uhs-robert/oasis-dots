"""Tests the runner's per-step timeout and how it ends a step: the whole process group, grandchildren and orphans
included, KILL for a step that ignores TERM, the slot a killed step held, and Ctrl-C of the whole check. Each case runs
a small driver in a child process that hands made-up steps with tiny timeouts to runner.StepPool.
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

sys.dont_write_bytecode = True
CHECK_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

DRIVER = """
import errno, json, os, signal, sys, types
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import runner, scopes
spec = json.loads(sys.argv[2])
os.chdir(runner.REPO_DIR)
if spec.get("select_always_ready"):
    runner.select = types.SimpleNamespace(select=lambda readers, writers, errors, timeout: (list(readers), [], []))
if "grace" in spec:
    runner.STOP_GRACE_SECS = spec["grace"]
if "scan_delay" in spec:
    # Stands for a /proc scan on a loaded machine: whatever forks meanwhile is missing from it.
    scan = runner.live_processes
    def slow_scan():
        found = scan()
        runner.time.sleep(spec["scan_delay"])
        return found
    runner.live_processes = slow_scan
if spec.get("no_pidfd"):
    # Stands for a kernel or sandbox without pidfd_open.
    def no_pidfd(pid):
        raise OSError(errno.ENOSYS, "pidfd_open not available")
    runner.os.pidfd_open = no_pidfd
if "unkillable" in spec:
    # Stands for a process no signal ends (stuck in the kernel, or another user's): signals to it are dropped.
    send = runner.send_signal
    def send_unless_unkillable(target, signum):
        try:
            with open(f"/proc/{target[0]}/cmdline", "rb") as handle:
                if handle.read().replace(b"\\0", b" ").strip() == spec["unkillable"].encode():
                    return
        except OSError:
            pass
        send(target, signum)
    runner.send_signal = send_unless_unkillable
pool = runner.StepPool(spec["logs"], spec["jobs"])
# Stands for a check started at a terminal. A check run as a background job (ship-batch runs it with `&`) starts with
# INT ignored, and the runner keeps it ignored, which would leave the Ctrl-C case nothing to test.
signal.signal(signal.SIGINT, signal.default_int_handler)
runner.abort_on_signals(pool)
steps = [
    scopes.Step(step["name"], "tree", step["command"], serial_lane=step.get("lane", False),
                **({"timeout_secs": step["timeout"]} if "timeout" in step else {}))
    for step in spec["steps"]
]
pool.run([step for step in steps if step.serial_lane], [step for step in steps if not step.serial_lane])
print("failed:" + "".join(" " + name for name in sorted(pool.failed)))
"""

LEADERS = "leaders"


# Writes its pid to $SCRATCH/<name> and sleeps: a child of whatever shell runs it.
def sleeper(name):
    return f'sleep 300 & echo $! >"$SCRATCH/{name}"'


def process_alive(pid):
    try:
        with open(f"/proc/{pid}/stat", "rb") as handle:
            stat = handle.read()
    except OSError:
        return False
    return stat[stat.rindex(b")") + 2 :].split()[0] != b"Z"


class StepTimeoutTest(unittest.TestCase):
    def setUp(self):
        self.scratch = tempfile.mkdtemp()
        self.logs = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.scratch, True)
        self.addCleanup(shutil.rmtree, self.logs, True)
        self.addCleanup(self.kill_recorded)
        self.env = {**os.environ, "SCRATCH": self.scratch, "XDG_RUNTIME_DIR": self.scratch}
        for name in ("CHECK_LOCK_HELD", "CHECK_NO_LOCK", "CHECK_HEAVY_SLOTS", "SANDBOX_REAL_XDG_RUNTIME_DIR"):
            self.env.pop(name, None)

    def pids_in(self, name):
        """The pids in $SCRATCH/<name>, or [] while it is missing or holds no whole pid yet."""
        try:
            with open(os.path.join(self.scratch, name)) as handle:
                words = handle.read().split()
        except FileNotFoundError:
            return []
        return [int(word) for word in words if word.isdigit()]

    def recorded_pids(self, names):
        """Every pid recorded in the named files, each of which must hold one: an empty record proves nothing."""
        pids = []
        for name in names:
            found = self.pids_in(name)
            self.assertTrue(found, f"no pid recorded in {name}")
            pids.extend(found)
        return pids

    def kill_recorded(self):
        """Kills and forgets the recorded processes and every step's process group, so a failed case leaves nothing
        behind for the next, such as a step that keeps spawning when the timeout fails to stop it."""
        for name in os.listdir(self.scratch):
            path = os.path.join(self.scratch, name)
            kill = os.killpg if name == LEADERS else os.kill
            for pid in self.pids_in(name):
                try:
                    kill(pid, signal.SIGKILL)
                except OSError:
                    pass
            os.remove(path)

    def stop_driver(self, process):
        self.kill_recorded()
        process.kill()
        process.wait(timeout=10)
        process.stdout.close()

    def driver(self, steps, jobs, **extra):
        # Each step's shell records itself, the leader of its process group.
        steps = [{**step, "command": f'echo $$ >>"$SCRATCH/{LEADERS}"; ' + step["command"]} for step in steps]
        spec = json.dumps({"logs": self.logs, "jobs": jobs, "steps": steps, **extra})
        process = subprocess.Popen(
            (sys.executable, "-B", "-c", DRIVER, CHECK_DIR, spec),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            env=self.env,
        )
        self.addCleanup(self.stop_driver, process)
        return process

    def run_steps(self, steps, jobs=2, **extra):
        started = time.monotonic()
        process = self.driver(steps, jobs, **extra)
        try:
            output = process.communicate(timeout=20)[0].decode()
        except subprocess.TimeoutExpired:
            self.stop_driver(process)
            self.fail("the check never ended")
        return output, time.monotonic() - started

    def failed_line(self, output):
        return next(line for line in output.splitlines() if line.startswith("failed:"))

    def assert_all_gone(self, names):
        pids = self.recorded_pids(names)
        deadline = time.monotonic() + 2
        while any(process_alive(pid) for pid in pids) and time.monotonic() < deadline:
            time.sleep(0.05)
        self.assertEqual([pid for pid in pids if process_alive(pid)], [])

    def wait_for_pids(self, names):
        deadline = time.monotonic() + 10
        while not all(self.pids_in(name) for name in names):
            self.assertLess(time.monotonic(), deadline, "the step never started its children")
            time.sleep(0.05)

    # A child, a grandchild, and an orphan whose parent exits: it moves to init but stays in the step's group.
    HUNG = (
        f"{sleeper('child')}; sh -c '{sleeper('grandchild')}; wait' & "
        f"sh -c '{sleeper('orphan')}'; wait"
    )

    def test_a_hung_step_fails_and_its_grandchildren_and_orphans_are_killed(self):
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                output, took = self.run_steps(
                    [{"name": "hung", "command": self.HUNG, "timeout": 0.5}, {"name": "after", "command": "true"}],
                    jobs,
                )
                self.assertEqual(self.failed_line(output), "failed: hung")
                self.assertIn("check: hung timed out after 0.5s and was killed with its processes", output)
                self.assertIn("== after", output)
                self.assertLess(took, 10)
                self.assert_all_gone(("child", "grandchild", "orphan"))

    def test_a_step_that_ignores_term_gets_kill_after_the_grace_period(self):
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                command = f"trap '' TERM; {sleeper('deaf')}; sh -c '{sleeper('deaf-grandchild')}; wait' & wait"
                output, took = self.run_steps([{"name": "deaf", "command": command, "timeout": 0.3}], jobs)
                self.assertEqual(self.failed_line(output), "failed: deaf")
                self.assertIn("timed out after 0.3s", output)
                # The grace period passed before the KILL, and the KILL came.
                self.assertGreaterEqual(took, 2)
                self.assertLess(took, 10)
                self.assert_all_gone(("deaf", "deaf-grandchild"))

    def test_a_live_step_that_writes_steadily_is_stopped(self):
        # select reports data at once every time, as it does for a writer that outruns the reader.
        command = 'echo $$ >"$SCRATCH/writer"; while :; do echo tick; sleep 0.05; done'
        output, _ = self.run_steps(
            [{"name": "writer", "command": command, "timeout": 0.5}], jobs=1, select_always_ready=True
        )
        self.assertEqual(self.failed_line(output), "failed: writer")
        self.assertIn("writer timed out after 0.5s", output)
        self.assert_all_gone(("writer",))

    def test_a_live_step_that_closes_its_output_and_keeps_running_is_stopped(self):
        command = f"exec >/dev/null 2>&1; {sleeper('quiet')}; wait"
        output, _ = self.run_steps([{"name": "quiet", "command": command, "timeout": 0.5}], jobs=1)
        self.assertEqual(self.failed_line(output), "failed: quiet")
        self.assertIn("quiet timed out after 0.5s", output)
        self.assert_all_gone(("quiet",))

    def test_children_started_during_the_stop_are_killed_too(self):
        # Ignores TERM and starts a TERM-ignoring child every 10 ms, so some are always newer than the last TERM round.
        command = "trap '' TERM; while :; do sleep 300 & echo $! >>\"$SCRATCH/spawned\"; sleep 0.01; done"
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                output, _ = self.run_steps([{"name": "spawner", "command": command, "timeout": 0.3}], jobs)
                self.assertEqual(self.failed_line(output), "failed: spawner")
                self.assert_all_gone(("spawned",))

    def test_children_started_during_a_slow_scan_are_killed_too(self):
        # Every scan takes longer than the grace period, so the children the spawner starts during the last scan
        # before its KILL are found only by a scan that ends after the deadline.
        command = "trap '' TERM; while :; do sleep 300 & echo $! >>\"$SCRATCH/spawned\"; sleep 0.01; done"
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                output, _ = self.run_steps(
                    [{"name": "spawner", "command": command, "timeout": 0.3}], jobs, scan_delay=0.3, grace=0.2
                )
                self.assertEqual(self.failed_line(output), "failed: spawner")
                self.assert_all_gone(("spawned",))

    def test_a_hung_step_is_killed_without_pidfd_open(self):
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                command = f"trap '' TERM; {self.HUNG}"
                output, _ = self.run_steps([{"name": "hung", "command": command, "timeout": 0.3}], jobs, no_pidfd=True)
                self.assertEqual(self.failed_line(output), "failed: hung")
                self.assertNotIn("may be left running", output)
                self.assert_all_gone(("child", "grandchild", "orphan"))

    def test_a_child_that_moved_to_a_group_of_its_own_is_killed(self):
        moved = 'trap "" TERM; echo $$ >"$SCRATCH/moved"; exec sleep 300'
        command = f"trap '' TERM; setsid sh -c '{moved}' & wait"
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                output, _ = self.run_steps([{"name": "mover", "command": command, "timeout": 0.5}], jobs)
                self.assertEqual(self.failed_line(output), "failed: mover")
                self.assert_all_gone(("moved",))

    def test_a_process_the_stop_cannot_end_is_named_in_the_step_output(self):
        command = f"{sleeper('stuck')}; sleep 301 & echo $! >\"$SCRATCH/unkillable\"; wait"
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                output, _ = self.run_steps(
                    [{"name": "stuck", "command": command, "timeout": 0.3}], jobs, unkillable="sleep 301", grace=0.2
                )
                self.assertEqual(self.failed_line(output), "failed: stuck")
                [unkillable] = self.recorded_pids(("unkillable",))
                self.assertIn(
                    "check: stuck: 1 of its processes outlived the stop (TERM, then KILL for 0.2s) and may be left"
                    f" running: {unkillable} (sleep 301)\n",
                    output,
                )
                self.assert_all_gone(("stuck",))

    def test_a_step_whose_processes_all_end_names_none(self):
        output, _ = self.run_steps([{"name": "hung", "command": self.HUNG, "timeout": 0.3}], jobs=2)
        self.assertEqual(self.failed_line(output), "failed: hung")
        self.assertNotIn("may be left running", output)

    def test_the_override_sets_the_limit_per_step(self):
        output, _ = self.run_steps(
            [
                {"name": "short-limit", "command": "sleep 1", "timeout": 0.2},
                {"name": "long-limit", "command": "sleep 1", "timeout": 5},
                {"name": "default-limit", "command": "sleep 1"},
            ]
        )
        self.assertEqual(self.failed_line(output), "failed: short-limit")
        self.assertIn("short-limit timed out after 0.2s", output)
        self.assertIn("== long-limit ok", output)
        self.assertIn("== default-limit ok", output)

    def test_the_default_limit_is_30_minutes(self):
        sys.path.insert(0, CHECK_DIR)
        import scopes

        self.assertEqual(scopes.Step("x", "tree", "true").timeout_secs, 30 * 60)

    def test_a_step_that_finishes_is_not_timed_out_and_does_not_wait_for_its_limit(self):
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                output, took = self.run_steps(
                    [
                        {"name": "quick", "command": "true", "timeout": 20},
                        {"name": "broken", "command": "exit 3", "timeout": 20},
                    ],
                    jobs,
                )
                self.assertEqual(self.failed_line(output), "failed: broken")
                self.assertIn("== quick", output)
                self.assertNotIn("timed out", output)
                self.assertLess(took, 10)

    def test_a_killed_step_frees_its_heavy_step_slot(self):
        if shutil.which("flock") is None:
            self.skipTest("the slot test needs flock")
        take = ". ./lib/check/lock.sh; CHECK_LOCK_WAIT_SECS=3 check_lock_take"
        output, _ = self.run_steps(
            [
                {"name": "holder", "command": f"{take} holder || exit 1; {sleeper('holder')}; wait", "lane": True, "timeout": 0.5},
                {"name": "next", "command": f"{take} next", "lane": True, "timeout": 10},
                {"name": "pooled", "command": "sleep 0.2", "timeout": 10},
            ],
            jobs=3,
        )
        self.assertEqual(self.failed_line(output), "failed: holder")
        self.assertIn("== next ok", output)
        self.assertIn("== pooled ok", output)
        self.assert_all_gone(("holder",))

    def test_interrupting_the_check_ends_every_step_group_and_removes_the_logs(self):
        for jobs in (1, 2):
            with self.subTest(jobs=jobs):
                self.kill_recorded()
                os.makedirs(self.logs, exist_ok=True)
                deaf = f"trap '' TERM; {sleeper('deaf')}; wait"
                steps = [{"name": "hung", "command": self.HUNG}]
                if jobs > 1:
                    steps.append({"name": "deaf", "command": deaf})
                process = self.driver(steps, jobs)
                self.wait_for_pids(("child", "grandchild", "orphan") + (("deaf",) if jobs > 1 else ()))
                process.send_signal(signal.SIGINT)
                self.assertEqual(process.wait(timeout=10), 1)
                process.stdout.close()
                self.assert_all_gone(("child", "grandchild", "orphan") + (("deaf",) if jobs > 1 else ()))
                self.assertFalse(os.path.exists(self.logs))


class PidReuseTest(unittest.TestCase):
    """A pid the stop signalled can end and go to an unrelated process before the next round."""

    def test_a_reused_pid_is_neither_signalled_nor_waited_for(self):
        sys.path.insert(0, CHECK_DIR)
        import runner

        unrelated = subprocess.Popen(("sleep", "300"))
        self.addCleanup(unrelated.wait)
        self.addCleanup(unrelated.kill)
        # The stop's first scan found a process with this pid that has since ended: its start time differs.
        scans = iter([{(unrelated.pid, b"0")}])
        started = time.monotonic()
        left = runner.end_processes(lambda processes: next(scans, set()))
        self.assertEqual(left, set())
        self.assertLess(time.monotonic() - started, runner.STOP_GRACE_SECS)
        self.assertIsNone(unrelated.poll())


if __name__ == "__main__":
    unittest.main()
