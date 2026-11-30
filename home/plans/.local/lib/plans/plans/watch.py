"""`plans watch`: wait for the docs one orchestrator handed over to need it, print one batch of events, and exit.

The orchestrator runs it as a background task, so the exit wakes it. The events are the difference between the docs
and the state file, which holds what earlier runs reported. So a change that lands while no watcher runs is reported by
the next one. The state is saved only after the print succeeds: a run that dies in between repeats its batch.
"""

import contextlib
import fcntl
import json
import os
import signal
import sys
import time

from typing import NamedTuple

from . import liveness, query, server, validate

DEFAULT_POLL_SECONDS = 5
DEFAULT_DEBOUNCE_SECONDS = 20
DEFAULT_REMIND_HOURS = 2
TAKEOVER_SECONDS = 5
TAKEOVER_POLL_SECONDS = 0.05
SECONDS_PER_HOUR = 3600
STATE_VERSION = 1
# A writer outside plans.store can leave a doc half written for a moment, so one failed parse proves nothing.
UNREADABLE_POLLS = 2
OWNER_WAIT = "owner:"
STOPPED_STATUSES = ("blocked", "parked")
STOP_SIGNALS = (signal.SIGTERM, signal.SIGINT, signal.SIGHUP)

DOC, UNREADABLE, GONE, OUT_OF_SCOPE = "doc", "unreadable", "gone", "out of scope"


class WatchError(Exception):
    pass


class Observation(NamedTuple):
    """One doc as a poll sees it. Two equal observations mean that nothing an event depends on changed."""
    kind: str
    owner: str = ""
    status: str = ""
    waiting_on: str = ""


class Reported(NamedTuple):
    """One doc as the orchestrator knows it. `owner` is None until the doc's first report."""
    owner: str = None
    status: str = ""
    waiting_on: str = ""
    unreadable: bool = False
    # Wall-clock seconds, set while `waiting_on` asks the owner.
    asked_at: float = None
    reminded_at: float = None


class Due(NamedTuple):
    key: str
    observation: Observation
    lines: list


def watched_by(doc, name):
    """The one place that decides which docs belong to the orchestrator `name`. Its own docs do not count, so its own
    writes never wake it. A doc outside the front matter subset is judged by the lines that did parse."""
    return doc.keys.get(validate.HANDED_BY) == name and validate.owner_of(doc) != name


def one_line(value):
    return " ".join(str(value).split()) if value is not None else ""


def key_of(path):
    return f"{os.path.basename(os.path.dirname(path))}/{os.path.splitext(os.path.basename(path))[0]}"


def id_of(key):
    return key.split("/", 1)[1]


def observe_doc(doc):
    return Observation(DOC, one_line(validate.owner_of(doc)), one_line(doc.keys.get("status")), one_line(doc.keys.get("waiting_on")))


class DocReader:
    """The watched docs of a repo, read again only when a file changed or an owner died, as the board does."""

    def __init__(self, root):
        self.root = root
        self.signature = None
        self.repo = None

    def read(self):
        """The repo, or None when a doc vanished during the read. The next poll reads it again."""
        # The signature comes before the read: a write in between shows as a change at the next poll.
        signature = server.docs_signature(self.root)
        if self.repo is not None and signature == self.signature and not self.holds_dead_owner():
            return self.repo
        self.repo = None
        try:
            repo = query.read_repo(self.root)
        except (OSError, UnicodeDecodeError):
            return None
        docs, _ = liveness.release_dead_owners(repo.docs)
        self.signature, self.repo = signature, repo._replace(docs=docs)
        return self.repo

    def holds_dead_owner(self):
        return any(validate.owner_of(doc) is not None and not liveness.owner_is_alive(doc) for doc in self.repo.docs)


def observe(repo, name, reported):
    """key -> Observation for each doc in scope and each doc in `reported`."""
    found = {}
    for doc in repo.docs:
        key = key_of(doc.path)
        if watched_by(doc, name):
            found[key] = observe_doc(doc)
        elif key in reported:
            found[key] = Observation(OUT_OF_SCOPE)
    for doc in repo.unreadable + repo.old_kind:
        key = key_of(doc.path)
        if key in reported or watched_by(doc, name):
            found[key] = Observation(UNREADABLE)
    return {**{key: Observation(GONE) for key in reported}, **found}


def event_lines(key, known, seen, root, remind_seconds, now):
    """The lines that tell the orchestrator how `seen` differs from what it knows. Empty for a silent change."""
    doc_id = id_of(key)
    if seen.kind == OUT_OF_SCOPE:
        return []
    if seen.kind == GONE:
        return [f"CLOSED {doc_id} {known.owner or validate.NO_SESSION}"]
    if seen.kind == UNREADABLE:
        return [] if known.unreadable else [f"UNREADABLE {os.path.join(root, '.plans', key + '.md')}"]
    lines = []
    owner = seen.owner or validate.NO_SESSION
    if seen.waiting_on and seen.waiting_on != known.waiting_on:
        lines.append(f"{'ASK' if asks_owner(seen) else 'HELD'} {doc_id} {owner}: {seen.waiting_on}")
    elif known.reminded_at is not None and seen.waiting_on and now - known.reminded_at >= remind_seconds:
        waited_hours = round((now - known.asked_at) / SECONDS_PER_HOUR, 1)
        lines.append(f"ASK {doc_id} {owner}: {seen.waiting_on} (still waiting {waited_hours:g}h)")
    if seen.status in STOPPED_STATUSES and seen.status != known.status:
        lines.append(f"BLOCKED {doc_id} {owner}")
    if not seen.owner and known.owner != "" and seen.status != query.FINISHED_STATUS:
        lines.append(f"ORPHAN {doc_id}")
    return lines


def asks_owner(observation):
    return observation.waiting_on.startswith(OWNER_WAIT)


def after_report(known, seen, now):
    """What the orchestrator knows once `seen` is reported, or None when the doc leaves the watch."""
    if seen.kind in (GONE, OUT_OF_SCOPE):
        return None
    if seen.kind == UNREADABLE:
        return known._replace(unreadable=True)
    asked_at = reminded_at = None
    if asks_owner(seen):
        asked_at = reminded_at = now
        if seen.waiting_on == known.waiting_on:
            asked_at, reminded_at = known.asked_at, known.reminded_at
    return Reported(seen.owner, seen.status, seen.waiting_on, False, asked_at, reminded_at)


class Files:
    """The watcher's files under `.logs/<project>/`, keyed by its name. The lock file is never deleted: two starts on
    two inodes both get the lock."""

    def __init__(self, root, project, name):
        self.directory = os.path.join(root, ".logs", project)
        stem = os.path.join(self.directory, f"plans-watch-{name}")
        self.state, self.lock, self.pid = stem + ".state", stem + ".lock", stem + ".pid"
        self.log_path = os.path.join(self.directory, "plans-watch.md")
        self.name = name

    def replace(self, path, text):
        """Only the lock holder writes, so the temp name is fixed, and one left by a kill is overwritten."""
        temp = path + ".tmp"
        with open(temp, "w", encoding="utf-8") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temp, path)

    def load_state(self, now):
        """key -> Reported. A missing or broken file is an empty baseline, which reports every standing event again."""
        try:
            with open(self.state, encoding="utf-8") as handle:
                data = json.load(handle)
            if data["version"] != STATE_VERSION:
                raise ValueError(f"version {data['version']}")
            return {key: reported_from(entry, now) for key, entry in data["docs"].items() if id_of(key)}
        except FileNotFoundError:
            return {}
        except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError) as failure:
            print(f"plans: {self.state}: {failure!r}; starting from an empty state", file=sys.stderr)
            return {}

    def save_state(self, reported):
        docs = {key: known._asdict() for key, known in sorted(reported.items())}
        self.replace(self.state, json.dumps({"version": STATE_VERSION, "docs": docs}, indent=2) + "\n")

    def log(self, message):
        # A full disk must not stop an event.
        with contextlib.suppress(OSError), open(self.log_path, "a", encoding="utf-8", errors="replace") as handle:
            handle.write(f"- {time.strftime('%Y-%m-%d %H:%M:%S')} {self.name} (pid {os.getpid()}): {message}\n")


def reported_from(entry, now):
    known = Reported(**entry)
    if not all(isinstance(text, str) for text in (known.status, known.waiting_on)) or not isinstance(known.owner, (str, type(None))):
        raise ValueError(f"bad entry {entry!r}")
    if known.asked_at is None or known.reminded_at is None:
        return known._replace(asked_at=None, reminded_at=None)
    if float(known.reminded_at) > now:
        # A clock set back since the report puts the next reminder off by the same step. Remind now and count from here.
        return known._replace(asked_at=now, reminded_at=0.0)
    return known._replace(asked_at=float(known.asked_at), reminded_at=float(known.reminded_at))


class Watcher:
    """The poll loop. `sleep(seconds)` returns True when the watcher must stop, also for 0 seconds."""

    def __init__(self, root, files, *, output, sleep, parent_is_alive, clock=time.monotonic, wall_clock=time.time,
                 poll_seconds=DEFAULT_POLL_SECONDS, debounce_seconds=DEFAULT_DEBOUNCE_SECONDS,
                 remind_hours=DEFAULT_REMIND_HOURS):
        self.root, self.files, self.output = root, files, output
        self.sleep, self.parent_is_alive = sleep, parent_is_alive
        # Debounce compares times of one run. Reminders compare times across runs and reboots.
        self.clock, self.wall_clock = clock, wall_clock
        self.poll_seconds, self.debounce_seconds = poll_seconds, debounce_seconds
        self.remind_seconds = remind_hours * SECONDS_PER_HOUR
        self.reader = DocReader(root)
        self.reported = files.load_state(wall_clock())
        # key -> (observation, when it was first seen, polls that saw it in a row)
        self.seen = {}
        self.first_due_at = None

    def run(self):
        started = False
        while self.parent_is_alive():
            repo = self.reader.read()
            if repo is not None:
                observations = observe(repo, self.files.name, self.reported)
                if not started and all(seen.kind == OUT_OF_SCOPE for seen in observations.values()):
                    if self.sleep(0):
                        return
                    self.write_output(["NONE"])
                    if self.reported:
                        self.files.save_state({})
                    return
                started = True
                if self.poll(observations):
                    return
            if self.sleep(self.poll_seconds):
                return

    def poll(self, observations):
        """Take in one poll. True when the run ends: it printed a batch, or it must stop."""
        self.track_new_docs(observations)
        self.note_observations(observations)
        due = self.due_and_silent_changes()
        if not due:
            self.first_due_at = None
            return False
        if self.first_due_at is None:
            self.first_due_at = self.clock()
        if self.clock() - self.first_due_at < self.debounce_seconds:
            return False
        # A successor that asked for a takeover during this poll reports the batch, not this run.
        if self.sleep(0) or not self.parent_is_alive():
            return True
        self.report(due)
        return True

    def track_new_docs(self, observations):
        """Save a doc at first sight, before its debounce, so that its removal is an event even after a quick stop."""
        new = observations.keys() - self.reported.keys()
        if new:
            self.reported.update({key: Reported() for key in new})
            self.files.save_state(self.reported)

    def note_observations(self, observations):
        now = self.clock()
        for key, observation in observations.items():
            previous = self.seen.get(key)
            if previous is not None and previous[0] == observation:
                self.seen[key] = (observation, previous[1], previous[2] + 1)
            else:
                self.seen[key] = (observation, now, 1)

    def due_and_silent_changes(self):
        """The events of every settled doc. A settled change without an event is saved at once."""
        due, changed = [], False
        wall_now = self.wall_clock()
        for key, (observation, since, polls) in sorted(self.seen.items()):
            if self.clock() - since < self.debounce_seconds or (observation.kind == UNREADABLE and polls < UNREADABLE_POLLS):
                continue
            known = self.reported[key]
            lines = event_lines(key, known, observation, self.root, self.remind_seconds, wall_now)
            if lines:
                due.append(Due(key, observation, lines))
            elif after_report(known, observation, wall_now) != known:
                self.mark_reported(key, observation, wall_now)
                changed = True
        if changed:
            self.files.save_state(self.reported)
        return due

    def report(self, due):
        """Print, then save what was printed. A write that lands in between is not in `due`, so the next run reports it."""
        lines = [line for item in due for line in item.lines]
        self.write_output(lines)
        wall_now = self.wall_clock()
        for item in due:
            self.mark_reported(item.key, item.observation, wall_now)
            known = self.reported.get(item.key)
            if known is not None and known.reminded_at is not None and any(line.startswith("ASK ") for line in item.lines):
                self.reported[item.key] = known._replace(reminded_at=wall_now)
        # Before the save: a printed line whose wake-up is lost stays findable in the log, also after a kill in between.
        for line in lines:
            self.files.log(line)
        self.files.save_state(self.reported)

    def mark_reported(self, key, observation, now):
        known = after_report(self.reported[key], observation, now)
        if known is None:
            del self.reported[key], self.seen[key]
        else:
            self.reported[key] = known

    def write_output(self, lines):
        # Bytes, because a locale that cannot encode a question must not stop the event on every restart.
        self.output.write("".join(line + "\n" for line in lines).encode("utf-8", "replace"))
        self.output.flush()


def process_start(pid):
    """The start time of a live process, which tells it from a later process with the same pid. None when it is gone
    or a zombie."""
    try:
        with open(f"/proc/{pid}/stat", "rb") as handle:
            # The comm in parentheses can hold spaces, so the fields count from the last ")".
            fields = handle.read().rsplit(b")", 1)[1].split()
        return None if fields[0] in (b"Z", b"X") else int(fields[19])
    except (OSError, ValueError, IndexError):
        return None


def parent_check(pid):
    if pid is None:
        return lambda: True
    started = process_start(pid)
    return lambda: started is not None and process_start(pid) == started


def signal_aware_sleep(seconds):
    """Sleep with STOP_SIGNALS blocked, so a stop lands only here and never inside a print or a state write."""
    return signal.sigtimedwait(STOP_SIGNALS, seconds) is not None


def take_lock(files, sleep):
    """Stop the watcher that runs under this name and take its lock. Returns the lock's descriptor, which holds it until
    the process ends, or None when this start was itself told to stop."""
    descriptor = os.open(files.lock, os.O_RDWR | os.O_CREAT, 0o644)
    deadline = time.monotonic() + TAKEOVER_SECONDS
    stopped = None
    while True:
        try:
            fcntl.flock(descriptor, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            pass
        # Read again on every try: another start can win the lock first, and its pid file follows the lock.
        holder = read_holder(files)
        if holder is not None and holder != stopped and terminate(*holder):
            stopped = holder
            files.log(f"takeover: stopped pid {holder[0]}")
        if time.monotonic() >= deadline:
            os.close(descriptor)
            raise WatchError(f"another plans watch holds {files.lock} and did not stop within {TAKEOVER_SECONDS} s")
        if sleep(TAKEOVER_POLL_SECONDS):
            os.close(descriptor)
            return None
    files.replace(files.pid, f"{os.getpid()} {process_start(os.getpid())}\n")
    return descriptor


def read_holder(files):
    try:
        with open(files.pid, encoding="utf-8") as handle:
            pid, started = handle.read().split()
        return int(pid), int(started)
    except (OSError, ValueError):
        return None


def terminate(pid, started):
    """SIGTERM the process that wrote the pid file. False when its pid now names another process, or none. The pidfd
    pins the process, so the pid is not reused between the check and the signal."""
    try:
        pidfd = os.pidfd_open(pid)
    except (OSError, ValueError, OverflowError):
        return False
    try:
        if process_start(pid) != started:
            return False
        signal.pidfd_send_signal(pidfd, signal.SIGTERM)
        return True
    except OSError:
        return False
    finally:
        os.close(pidfd)


def run(root, project, name, parent_pid=None, **timing):
    """Watch until a batch is printed, a stop signal arrives or the parent is gone."""
    signal.pthread_sigmask(signal.SIG_BLOCK, STOP_SIGNALS)
    parent_is_alive = parent_check(parent_pid)
    # Before the takeover: a start for a dead orchestrator must not stop a live one's watcher.
    if not parent_is_alive():
        return
    if sys.stdout is None:
        raise WatchError("stdout is closed")
    files = Files(root, project, name)
    os.makedirs(files.directory, exist_ok=True)
    descriptor = take_lock(files, signal_aware_sleep)
    if descriptor is None:
        return
    files.log("start")
    Watcher(root, files, output=sys.stdout.buffer, sleep=signal_aware_sleep, parent_is_alive=parent_is_alive, **timing).run()
