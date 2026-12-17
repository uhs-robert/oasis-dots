#!/usr/bin/env python3
"""The check runner behind lib/check.sh, whose header documents the command; the steps and scopes are in scopes.py.

Callers parse the output (ship-batch, lib/check/tests/scope.sh reading --plan), so its lines, exit
codes and environment variables match the shell runner this replaced. Run it with `python3 -B`, as the shim does:
lib/check/ must never get a __pycache__.
"""

import fnmatch
import glob
import locale
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time

sys.dont_write_bytecode = True

CHECK_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_DIR = os.path.dirname(os.path.dirname(CHECK_DIR))
sys.path.insert(0, CHECK_DIR)
import scopes  # noqa: E402

USAGE = "usage: lib/check.sh [--plan] [--changed <base> | --paths-from <file|->] [--only <step>[,<step>...]]"
SHELL_GROUP_NAMES = ("plain", "sourcing", "agent")
FAILURE_TAIL_LINES = 25
# How long a stopped step's processes get to exit on TERM before they get KILL.
STOP_GRACE_SECS = 2


class UsageError(Exception):
    pass


class Options:
    def __init__(self, argv):
        self.plan = False
        self.changed_base = ""
        self.paths_from = ""
        self.only = []
        args = list(argv)
        while args:
            arg = args.pop(0)
            if arg == "--plan":
                self.plan = True
            elif arg in ("--changed", "--paths-from") and args:
                # An empty value counts as not given, as the shell's `[ -n ]` tests did.
                setattr(self, "changed_base" if arg == "--changed" else "paths_from", args.pop(0))
            elif arg == "--only" and args:
                names = [name for name in args.pop(0).split(",") if name]
                if not names:
                    raise UsageError
                self.only.extend(names)
            else:
                raise UsageError

    def unknown_steps(self):
        known = {step.name for step in scopes.STEPS}
        return [name for name in self.only if name not in known]


def env_set(name):
    return bool(os.environ.get(name))


def job_count():
    """CHECK_JOBS, default half the cores, clamped to [1, 4] even when set."""
    wanted = os.environ.get("CHECK_JOBS", "")
    if not wanted:
        try:
            cores = int(subprocess.run(("nproc",), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout)
        except (OSError, ValueError):
            cores = 2
        wanted = str(cores // 2)
    try:
        jobs = int(wanted)
    except ValueError:
        # The shell's `[ "$jobs" -le 4 ] || jobs=4` took a non-number as too many.
        jobs = 4
    return max(1, min(jobs, 4))


def lower_priority():
    """What lib/check/lock.sh's check_lower_priority does for the shell: nice 19 and the idle IO class, inherited by
    every step. Done before any thread starts, since both are per thread on Linux and a new thread copies its
    creator's."""
    try:
        os.setpriority(os.PRIO_PROCESS, 0, 19)
    except OSError:
        pass
    if shutil.which("ionice"):
        subprocess.run(
            ("ionice", "-c", "3", "-p", str(os.getpid())), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
        )


def read_lines(data):
    """The lines of data as `while read` sees them, keeping a final line with no newline."""
    lines = data.split(b"\n")
    if lines[-1] == b"":
        lines.pop()
    return [os.fsdecode(line) for line in lines]


def git_lines(*args):
    """git's stdout lines, or None when it fails; its stderr is dropped."""
    result = subprocess.run(("git", *args), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=False)
    return read_lines(result.stdout) if result.returncode == 0 else None


class ChangeSet:
    """What this run is scoped to: the scopes the changed paths reach ("all" for a full run), the changed paths, and
    whether any was deleted."""

    def __init__(self, reached, changed, any_deleted, label):
        self.reached = reached
        self.changed = changed
        self.any_deleted = any_deleted
        self.label = label

    @classmethod
    def from_options(cls, options):
        full = env_set("CHECK_FULL")
        if options.paths_from and not full:
            return cls.from_path_list(options.paths_from)
        if options.changed_base and not full:
            change_set = cls.from_diff(options.changed_base)
            if change_set:
                return change_set
            print(f"check: cannot diff against {options.changed_base}, running everything", file=sys.stderr)
        return cls({"all"}, set(), False, "full")

    @classmethod
    def from_path_list(cls, source):
        """A path list is trusted as given (no untracked files added); a listed path that is gone counts as deleted."""
        if source == "-":
            data = sys.stdin.buffer.read()
        else:
            with open(source, "rb") as handle:
                data = handle.read()
        changed = {path for path in read_lines(data) if path}
        any_deleted = any(not os.path.lexists(path) for path in changed)
        return cls(reached_by(changed), changed, any_deleted, f"scoped to {len(changed)} listed files")

    @classmethod
    def from_diff(cls, base):
        """None when base is no commit or git cannot diff against it."""
        verified = subprocess.run(
            ("git", "rev-parse", "--verify", "-q", base + "^{commit}"), stdout=subprocess.DEVNULL, check=False
        )
        if verified.returncode != 0:
            return None
        changed_lines = git_lines("diff", "--name-only", "--no-renames", base, "--")
        untracked = git_lines("ls-files", "-o", "--exclude-standard") if changed_lines is not None else None
        if untracked is None:
            return None
        changed = set(changed_lines) | set(untracked)
        any_deleted = bool(git_lines("diff", "--name-only", "--no-renames", "--diff-filter=D", base, "--"))
        return cls(reached_by(changed), changed, any_deleted, f"scoped to {len(changed)} files changed since {base}")


def reached_by(paths):
    reached = set()
    for path in paths:
        reached.update(scopes.path_scopes(path).split())
    return reached


def sorted_like_shell(names):
    """In the order the shell sorts a glob's matches or `sort` its lines: the locale's collation."""
    return sorted(names, key=locale.strxfrm)


def expand_glob(pattern):
    """A shell glob's matches, or the pattern itself as the shell leaves it when nothing matches."""
    if not glob.has_magic(pattern):
        return [pattern]
    return sorted_like_shell(glob.glob(pattern)) or [pattern]


def agent_shell_files():
    """Tracked *.sh plus extension-less files with a sh/bash shebang. Paths git quotes name no file and so drop out."""
    excludes = [":!:" + path for path in scopes.AGENT_SHELL_EXCLUDES]
    shebang = re.compile(scopes.AGENT_SHEBANG)
    found = []
    for path in git_lines("ls-files", "--", *scopes.AGENT_SHELL_ROOTS, *excludes) or []:
        if not os.path.isfile(path) or os.path.islink(path):
            continue
        name = path.rsplit("/", 1)[-1]
        if fnmatch.fnmatchcase(name, "*.sh"):
            found.append(path)
        elif not fnmatch.fnmatchcase(name, "*.*"):
            with open(path, "rb") as handle:
                first_line = os.fsdecode(handle.readline().rstrip(b"\n"))
            if shebang.search(first_line):
                found.append(path)
    return found


class ShellLists:
    """The shell files per group: every member (whole), the members shellcheck lints this run (lint) and those shfmt
    checks (fmt). Scoped, shfmt sees only changed files, and shellcheck lints a group whole when any member changed,
    since a member can source another."""

    def __init__(self, change_set):
        self.whole = {
            group: [file for pattern in patterns for file in expand_glob(pattern)]
            for group, patterns in scopes.SHELL_GROUPS.items()
        }
        self.whole["agent"] = agent_shell_files()
        if "all" in change_set.reached:
            self.lint = dict(self.whole)
            self.fmt = dict(self.whole)
            return
        self.fmt = {
            group: [file for file in files if file in change_set.changed] for group, files in self.whole.items()
        }
        # A sourced file is read by shellcheck only when it is on the same command line, and a deleted file is in no
        # group any more yet a member that sourced it now fails: so any member changed, or any deletion, lints a group.
        self.lint = {
            group: files if self.fmt[group] or change_set.any_deleted else [] for group, files in self.whole.items()
        }

    def write(self, logs):
        """The lists the shellcheck and shfmt steps read from $CHECK_LOGS."""
        for group in SHELL_GROUP_NAMES:
            for suffix, lists in ((".list", self.lint), (".fmt.list", self.fmt)):
                with open(os.path.join(logs, group + suffix), "wb") as handle:
                    handle.write(b"".join(os.fsencode(file) + b"\n" for file in lists[group]))


def step_in_scope(step, change_set, shell_lists):
    """The cheap always-run steps, or one a changed path reaches."""
    if "all" in change_set.reached or step.scope == "tree":
        return True
    if step.scope == "shell":
        lists = shell_lists.fmt if step.name == "shfmt" else shell_lists.lint
        return any(lists[group] for group in SHELL_GROUP_NAMES)
    return step.scope in change_set.reached


missing_tool_cache = {}


def missing_tool(step):
    """The skip line of a step whose optional tool is missing, or ""."""
    if step.name not in missing_tool_cache:
        missing = any(shutil.which(tool) is None for tool in step.needs) or (
            step.probe and subprocess.run(("sh", "-c", step.probe), check=False).returncode != 0
        )
        missing_tool_cache[step.name] = f"skip: {step.skip_reason}" if missing else ""
    return missing_tool_cache[step.name]


def write_out(data, stream=None):
    stream = stream or sys.stdout
    stream.flush()
    stream.buffer.write(data)
    stream.buffer.flush()


def print_out(text, stream=None):
    write_out(text.encode() + b"\n", stream)


def process_stat(pid):
    """The fields of /proc/<pid>/stat after the command name (state, the parent's pid, the process group, ..., the start
    time at index 19), or None once the process is gone. The name may hold spaces and parentheses, so the fields count
    from its last closing one."""
    try:
        with open(f"/proc/{pid}/stat", "rb") as handle:
            stat = handle.read()
    except OSError:
        return None
    return stat[stat.rindex(b")") + 2 :].split()


def identity(pid, fields):
    """A process as the stop tracks it: its pid with its start time, so a pid reused by an unrelated process during a
    stop is never taken for the one it replaced."""
    return pid, fields[19]


def live_processes():
    """The fields of every live process (not a zombie), by pid."""
    found = {}
    for entry in os.listdir("/proc"):
        fields = process_stat(entry) if entry.isdigit() else None
        if fields and fields[0] != b"Z":
            found[int(entry)] = fields
    return found


def descendants(processes, root=None):
    """Every process of the processes scan below root (default this one): a step's shell may have children of its own,
    and one that moved to a process group of its own is still found here while its parent lives."""
    children = {}
    for pid, fields in processes.items():
        children.setdefault(int(fields[1]), []).append(pid)
    found, pending = set(), [os.getpid() if root is None else root]
    while pending:
        for child in children.get(pending.pop(), []):
            found.add(identity(child, processes[child]))
            pending.append(child)
    return found


def group_members(processes, pgids):
    """Every process of the processes scan in one of the process groups pgids, wherever it sits in the tree: a child
    whose parent died has moved to init but kept its group."""
    return {identity(pid, fields) for pid, fields in processes.items() if int(fields[2]) in pgids}


def end_processes(find_targets):
    """TERM to what find_targets(scan) returns from a scan of live_processes(), again each round for what a TERM trap
    starts, then KILL each round to whatever is left after the grace period: a step can trap or ignore TERM, and a
    process can fork while a scan runs, which the next scan finds. Returns the processes still running when it gives
    up, each sent KILL by then, so the caller can name them."""
    signalled = set()
    if not signal_rounds(find_targets, signal.SIGTERM, signalled):
        return set()
    if not signal_rounds(find_targets, signal.SIGKILL, signalled):
        return set()
    # The last round's processes were sent KILL just now: name only those a fresh scan still finds.
    time.sleep(0.05)
    processes = live_processes()
    left = find_targets(processes) | running(signalled, processes)
    for target in left:
        send_signal(target, signal.SIGKILL)
    return left


def signal_rounds(find_targets, signum, signalled):
    """Sends signum to the targets of each scan and to those of signalled still running, until a scan finds none of
    them (returns the empty set) or STOP_GRACE_SECS pass (returns those the last scan found). TERM goes once to each
    process, so a TERM trap is not run over and over; KILL goes again each round, harmless to one already dying."""
    deadline = time.monotonic() + STOP_GRACE_SECS
    while True:
        processes = live_processes()
        found = find_targets(processes) | running(signalled, processes)
        if not found:
            return found
        for target in found:
            if signum == signal.SIGKILL or target not in signalled:
                send_signal(target, signum)
            signalled.add(target)
        # Checked only after the signals, so what the last scan found is never dropped unsignalled.
        if time.monotonic() > deadline:
            return found
        time.sleep(0.05)


def left_running_message(name, left):
    """The line a stopped step's log ends with when processes outlived the stop, naming each (the first ten)."""
    names = []
    for pid, _ in sorted(left)[:10]:
        try:
            with open(f"/proc/{pid}/cmdline", "rb") as handle:
                command = handle.read().replace(b"\0", b" ").decode(errors="replace").strip()
        except OSError:
            command = "gone by now"
        names.append(f"{pid} ({command})")
    more = f" and {len(left) - 10} more" if len(left) > 10 else ""
    return (
        f"check: {name}: {len(left)} of its processes outlived the stop (TERM, then KILL for {STOP_GRACE_SECS}s) and may"
        f" be left running: {', '.join(names)}{more}\n"
    ).encode()


def duration_text(secs):
    return f"{secs // 60:g} min" if secs >= 60 and secs % 60 == 0 else f"{secs:g}s"


def timeout_message(step):
    load = os.getloadavg()[0]
    return (
        f"check: {step.name} timed out after {duration_text(step.timeout_secs)} and was killed with its processes"
        f" (load average {load:.1f}); its limit is timeout_secs in lib/check/scopes.py\n"
    ).encode()


def temp_home_env(env, home):
    """env with HOME and the XDG base dirs under home, seeded with the empty .config/quickshell the theme generators
    expect. XDG_RUNTIME_DIR stays: tests that need a socket dir make their own."""
    os.makedirs(os.path.join(home, ".config", "quickshell"))
    return {
        **env,
        "HOME": home,
        "XDG_CONFIG_HOME": os.path.join(home, ".config"),
        "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
        "XDG_CACHE_HOME": os.path.join(home, ".cache"),
        "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
    }


class StepPool:
    """Runs the steps. A failing step's log is kept for the tail printed at the end."""

    def __init__(self, logs, jobs):
        self.logs = logs
        self.jobs = jobs
        self.env = {**os.environ, "CHECK_LOGS": logs, "CHECK_JOBS": str(jobs), "PWD": REPO_DIR}
        # Held to print a step's block whole and to start a step, so a stop sees every step that started.
        self.lock = threading.RLock()
        self.stopping = False
        self.failed = set()
        # The running steps' processes by pid, each the leader of its own process group.
        self.running = {}
        # The temp HOMEs not yet removed, so abort() finds each from the moment it exists until it is gone.
        self.homes = set()

    def log_path(self, step):
        return os.path.join(self.logs, step.name + ".log")

    def start(self, step, live):
        """The step's process and its open log, or None once the run is being stopped. A live step's output comes
        through a pipe, otherwise it goes to the log file.

        Each step leads a process group of its own, so a timeout can end all of it, grandchildren that outlived their
        parent included. So the terminal's INT no longer reaches a step: abort() ends the steps instead. And stdin is
        never the check's, since a step outside the terminal's foreground group that read it would be stopped."""
        with self.lock:
            if self.stopping:
                return None
            log = open(self.log_path(step), "wb")
            home = None
            try:
                env = self.env
                if step.temp_home:
                    home = tempfile.mkdtemp(prefix=f"check-home-{step.name}-")
                    self.homes.add(home)
                    env = temp_home_env(self.env, home)
                # close_fds keeps lock.sh's slot descriptor (fd 7), and any other, from the steps.
                process = subprocess.Popen(
                    ("sh", "-c", step.command),
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.PIPE if live else log,
                    stderr=subprocess.STDOUT,
                    env=env,
                    process_group=0,
                )
            except Exception as error:
                # A step that never started must fail the run, not vanish from it.
                log.close()
                if home:
                    shutil.rmtree(home, ignore_errors=True)
                    self.homes.discard(home)
                self.failed.add(step.name)
                print_out(f"== {step.name} FAILED (could not start: {error})")
                return None
            self.running[process.pid] = process
            process.check_home = home
            return process, log

    def end_step(self, step, process):
        """Ends a step's process group and every process below it (one that left the group too) and reaps it. The step's
        unreaped leader keeps its group id from being reused until the wait. Returns the line naming what outlived the
        stop, or nothing."""
        left = end_processes(
            lambda processes: group_members(processes, {process.pid}) | descendants(processes, process.pid)
        )
        process.wait()
        return left_running_message(step.name, left) if left else b""

    def finished(self, process):
        with self.lock:
            self.running.pop(process.pid, None)
        home = process.check_home
        if home:
            shutil.rmtree(home, ignore_errors=True)
            with self.lock:
                self.homes.discard(home)

    def run_live(self, step):
        """One step at a time: its output shows as it comes, and goes to its log too."""
        print_out(f"== {step.name}")
        started = self.start(step, live=True)
        if started is None:
            return
        process, log = started
        deadline = time.monotonic() + step.timeout_secs
        timed_out = False
        left_running = b""
        with log:
            while True:
                # Checked on every pass, since a step that writes steadily never lets select time out.
                left = deadline - time.monotonic()
                if left <= 0:
                    if timed_out:
                        # A process that left the step's group and tree still holds the pipe: stop reading it.
                        break
                    timed_out = True
                    left_running = self.end_step(step, process)
                    deadline = time.monotonic() + STOP_GRACE_SECS
                    continue
                ready, _, _ = select.select((process.stdout,), (), (), left)
                if not ready:
                    continue
                chunk = os.read(process.stdout.fileno(), 65536)
                if not chunk:
                    break
                write_out(chunk)
                log.write(chunk)
            process.stdout.close()
            if not timed_out:
                # The step closed its output, yet it can still be running.
                try:
                    process.wait(timeout=max(0, deadline - time.monotonic()))
                except subprocess.TimeoutExpired:
                    timed_out = True
                    left_running = self.end_step(step, process)
            status = process.wait()
            if timed_out:
                message = timeout_message(step) + left_running
                write_out(message)
                log.write(message)
            if status != 0 or timed_out:
                self.failed.add(step.name)
        self.finished(process)

    def run_buffered(self, step):
        """One of several at once: its output is buffered in its log, so parallel steps never interleave."""
        started_at = int(time.time())
        started = self.start(step, live=False)
        if started is None:
            return
        process, log = started
        timed_out = False
        with log:
            try:
                status = process.wait(timeout=step.timeout_secs)
            except subprocess.TimeoutExpired:
                timed_out = True
                left_running = self.end_step(step, process)
                status = process.returncode
                log.write(timeout_message(step) + left_running)
        self.finished(process)
        took = int(time.time()) - started_at
        with self.lock:
            if self.stopping:
                return
            if status != 0 or timed_out:
                self.failed.add(step.name)
                print_out(f"== {step.name} FAILED ({took}s)")
                with open(self.log_path(step), "rb") as log:
                    write_out(log.read())
            else:
                print_out(f"== {step.name} ok ({took}s)")

    def run(self, lane_steps, other_steps):
        """The serial-lane steps one after another in a lane of their own, the rest in a pool of the remaining jobs."""
        if self.jobs <= 1:
            for step in lane_steps + other_steps:
                self.run_live(step)
            return
        threads = []
        pool_size = self.jobs
        if lane_steps:
            pool_size -= 1
            threads.append(threading.Thread(target=lambda: [self.run_buffered(step) for step in lane_steps]))
        queue = list(other_steps)
        queue_lock = threading.Lock()

        def pool_worker():
            while True:
                with queue_lock:
                    if not queue:
                        return
                    step = queue.pop(0)
                self.run_buffered(step)

        threads.extend(threading.Thread(target=pool_worker) for _ in range(min(pool_size, len(other_steps))))
        for thread in threads:
            thread.daemon = True
            thread.start()
        for thread in threads:
            thread.join()

    def abort(self):
        """Ends every running step, its children and its whole process group included, removes the temp dir and exits
        1. Each step has a group of its own, so a signal sent to this process alone would otherwise leave them
        running. The lock is held to the end, so no step starts and no log is opened behind the removal."""
        with self.lock:
            self.stopping = True
            # A reaped leader's pid can be reused by an unrelated group.
            groups = {pid for pid, process in self.running.items() if process.returncode is None}
            left = end_processes(lambda processes: descendants(processes) | group_members(processes, groups))
            if left:
                write_out(left_running_message("the stopped check", left))
            shutil.rmtree(self.logs, ignore_errors=True)
            for home in self.homes:
                shutil.rmtree(home, ignore_errors=True)
            os._exit(1)


def send_signal(target, signum):
    """Signals the process target names (pid, start time), and not an unrelated one that got its pid: the pidfd pins
    whatever holds the pid when it opens, and a matching start time read after that proves it is the same process."""
    pid, started = target
    try:
        pidfd = os.pidfd_open(pid)
    except ProcessLookupError:
        return
    except OSError:
        # No pidfd (a kernel before 5.3, a seccomp filter, no free descriptor): a step left unsignalled would hang the
        # check in its wait, so signal by pid after the start-time check, with only that check's short window for reuse.
        pidfd = None
    try:
        fields = process_stat(pid)
        if fields and fields[19] == started:
            if pidfd is None:
                os.kill(pid, signum)
            else:
                signal.pidfd_send_signal(pidfd, signum)
    except OSError:
        pass
    finally:
        if pidfd is not None:
            os.close(pidfd)


def running(targets, processes):
    """Those of targets (pid, start time) still running in the processes scan."""
    return {target for target in targets if (fields := processes.get(target[0])) and fields[19] == target[1]}


def tail(data, count):
    """tail -n count: a last line with no newline counts as a line."""
    lines = data.split(b"\n")
    ends_with_newline = lines[-1] == b""
    if ends_with_newline:
        lines.pop()
    return b"\n".join(lines[-count:]) + (b"\n" if ends_with_newline and lines else b"")


def name_list(names):
    """Names as the summary line lists them: each after a space."""
    return "".join(" " + name for name in names)


def summary_line(label, ran, skipped_by_scope, skipped_by_request):
    """The line callers parse for what ran (lib/check/tests/scope.sh and ship-batch)."""
    line = f"check: {label}; ran:{name_list(ran)};"
    line += f" skipped by scope:{name_list(skipped_by_scope) or ' none'}"
    if skipped_by_request:
        line += f"; skipped by request:{name_list(skipped_by_request)}"
    return line


def print_failures(failed, pool):
    print_out("FAILED:" + name_list(step.name for step in failed), sys.stderr)
    for step in failed:
        with open(pool.log_path(step), "rb") as log:
            last_lines = tail(log.read(), FAILURE_TAIL_LINES)
        write_out(f"\n== {step.name} (last {FAILURE_TAIL_LINES} lines)\n".encode() + last_lines, sys.stderr)


def run(options, logs, pool):
    change_set = ChangeSet.from_options(options)
    shell_lists = ShellLists(change_set)

    skip_steps = f" {os.environ.get('CHECK_SKIP_STEPS', '')} "
    ran, skipped_by_scope, skipped_by_request, skip_lines = [], [], [], set()
    for step in scopes.STEPS:
        # A step --only leaves out is not skipped, it is outside the run, so no summary list names it.
        if options.only and step.name not in options.only:
            continue
        if f" {step.name} " in skip_steps:
            skipped_by_request.append(step.name)
            continue
        if not step_in_scope(step, change_set, shell_lists):
            skipped_by_scope.append(step.name)
            continue
        # The plan is the same on a machine without the tools, so the scope test does not depend on them.
        missing = "" if options.plan else missing_tool(step)
        if missing:
            skip_lines.add(missing)
            continue
        ran.append(step)

    for line in sorted_like_shell(skip_lines):
        print_out(line)
    ran_names = [step.name for step in ran]
    label = change_set.label
    if options.only:
        label = "only " + ",".join(options.only) + ("" if label == "full" else ", " + label)
    print_out(summary_line(label, ran_names, skipped_by_scope, skipped_by_request))

    if options.plan:
        for group in SHELL_GROUP_NAMES:
            for file in shell_lists.lint[group]:
                print_out(f"shellcheck {group}: {file}")
        return 0

    shell_lists.write(logs)
    pool.run([step for step in ran if step.serial_lane], [step for step in ran if not step.serial_lane])

    failed = [step for step in ran if step.name in pool.failed]
    if failed:
        print_failures(failed, pool)
        return 1

    print_out("All checks passed")
    return 0


def abort_on_signals(pool):
    """INT, TERM and HUP end the run and its steps. HUP too, since a closed terminal no longer reaches the steps in
    their own process groups."""

    def abort_on_signal(signum, frame):
        pool.abort()

    for signum in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        # A signal ignored when the check started (INT in a background job) stays ignored, as it did for the shell.
        if signal.getsignal(signum) is not signal.SIG_IGN:
            signal.signal(signum, abort_on_signal)


STALE_SECS = 24 * 60 * 60


def check_cache_dir():
    """The absolute folder for every temp file of a check, or None when no safe one exists. Resolved from the caller's
    XDG_CACHE_HOME, so it must run before a temp_home step replaces that variable."""
    home = os.environ.get("HOME", "")
    cache = os.environ.get("XDG_CACHE_HOME") or (os.path.join(home, ".cache") if home else "")
    if not cache or not os.path.isabs(cache):
        return None
    path = os.path.realpath(os.path.join(cache, "dotfiles", "check"))
    if path == "/" or (home and path == os.path.realpath(home)):
        return None
    return path


def sweep_stale(folder, now=None):
    """Removes what a killed run left: entries directly inside folder whose own mtime is over a day old. A symlink is
    unlinked, never followed. Each run lives in one fresh top-level entry and lasts well under a day, so the entry's
    mtime (set when the run created it, moved when a direct child is made) never passes a live run's."""
    now = time.time() if now is None else now
    try:
        entries = list(os.scandir(folder))
    except OSError:
        return
    for entry in entries:
        try:
            if now - entry.stat(follow_symlinks=False).st_mtime <= STALE_SECS:
                continue
            if entry.is_dir(follow_symlinks=False):
                shutil.rmtree(entry.path, ignore_errors=True)
            else:
                os.unlink(entry.path)
        except OSError:
            pass


def use_check_cache_as_tmpdir():
    """Points every temp file of this run and its steps at disk, not at the /tmp tmpfs that other sessions can fill.
    Without a usable folder, TMPDIR stays as it was."""
    folder = check_cache_dir()
    if folder is None:
        return
    try:
        os.makedirs(folder, exist_ok=True)
    except OSError:
        return
    sweep_stale(folder)
    # A folder that exists but takes no new entries would fail a shell mktemp, which unlike tempfile has no /tmp fallback.
    try:
        os.rmdir(tempfile.mkdtemp(dir=folder))
    except OSError:
        return
    os.environ["TMPDIR"] = folder
    # tempfile caches its answer at the first call.
    tempfile.tempdir = None


def main(argv):
    try:
        options = Options(argv)
    except UsageError:
        print(USAGE, file=sys.stderr)
        return 2
    unknown = options.unknown_steps()
    if unknown:
        steps = " ".join(step.name for step in scopes.STEPS)
        print(f"check: unknown step {', '.join(repr(name) for name in unknown)}; steps: {steps}", file=sys.stderr)
        return 2
    try:
        locale.setlocale(locale.LC_COLLATE, "")
    except locale.Error:
        # A locale the environment names but the host lacks: the shell warned and sorted in C order, so do the same.
        pass
    os.chdir(REPO_DIR)
    if not options.plan:
        lower_priority()
    use_check_cache_as_tmpdir()
    logs = tempfile.mkdtemp()
    pool = StepPool(logs, job_count())

    abort_on_signals(pool)
    try:
        return run(options, logs, pool)
    except BrokenPipeError:
        # The reader of the output is gone (`| head`): end quietly, as the shell did on SIGPIPE.
        pool.abort()
    except OSError as error:
        print(f"check: {error}", file=sys.stderr)
        return 1
    finally:
        shutil.rmtree(logs, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
