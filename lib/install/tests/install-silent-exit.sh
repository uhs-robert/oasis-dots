#!/usr/bin/env bash
# Tests that a failed or interrupted install never ends in silence and that each real run keeps a log (#1781).
# It copies install.sh and the install libraries into a scratch tree, replaces every install step with a stub and runs the
# copy under a temporary HOME and PATH. Nothing touches the system. The terminal cases drive a pseudo-terminal with python.
# Covered: the re-exec under script (arguments, exit code, guard, no terminal, script missing or failing, unwritable log
# directory, --help, bad options), INT, TERM and HUP reaching the inner run once, the outer shell being signalled, ERR
# bookkeeping (plain, function, command substitution, quiet `||` lists and subshells), optional steps, die, the git
# identity prompt, seed_generated_defaults, log mode and retention, and prompts under the re-exec.
set -u
repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/../../.." && pwd)
scratch=$(mktemp -d) || exit 1
trap 'rm -rf "$scratch"' EXIT
failures=0
fail() {
  echo "FAIL: $*"
  failures=$((failures + 1))
}

if ! command -v python3 >/dev/null 2>&1; then
  echo "skip: python3 is missing"
  exit 0
fi

tree="$scratch/tree"
mkdir -p "$tree/lib/install" "$tree/home/pkg/.config" "$scratch/stubs" "$scratch/home"
cp "$repo_dir/install.sh" "$tree/"
cp -R "$repo_dir/lib/common" "$tree/lib/"
cp "$repo_dir"/lib/install/*.sh "$tree/lib/install/"
[[ -d $repo_dir/packages ]] && cp -R "$repo_dir/packages" "$tree/"
printf '#!/usr/bin/env bash\nexit 1\n' >"$scratch/stubs/systemctl"
chmod +x "$scratch/stubs/systemctl"

# Sourced last by load.sh, so these replace the real steps. STUB_SCENARIO picks one behavior.
cat >"$tree/lib/install/zz-stubs.sh" <<'EOF'
for _step in require_cmd ensure_cmd install_packages install_aur_packages install_luarocks_packages \
  install_pipx_packages bootstrap_rust install_dev_tools clone_repos install_fonts bootstrap_tmuxifier \
  migrate_unfold_systemd migrate_quickshell_lock_assets migrate_quickshell_state migrate_quickshell_input \
  migrate_quickshell_weather migrate_retire_tbkeys do_stow seed_generated_defaults prompt_optional \
  setup_git_identity setup_git_hooks install_artcraft install_voxcmd install_desertfox_host install_nvim_config \
  setup_root_symlinks bootstrap_neovim install_system_files install_desertfox_browser_module setup_pacman_tweaks \
  set_default_shell setup_snapper setup_tailnet_ssh setup_syncthing setup_agent_host install_greetd enable_keyd \
  enable_power_profiles install_steam install_nvidia setup_voxtype setup_calendar_timer setup_shadow_reap_timer setup_tmux_save_timer \
  retire_voxcmd_firefox_extension print_manual_installs read_ini_section; do
  [[ $_step == setup_git_identity && ${STUB_SCENARIO:-} == real_identity ]] && continue
  eval "$_step() { :; }"
done
require_arch() { DISTRO=arch; }
hold() { echo "HOLD-READY $$"; sleep 30 & local sleeper=$!; wait "$sleeper"; }
# A real step blocks in a foreground child, so bash defers its trap until the child ends.
hold_foreground() { echo "HOLD-READY $$"; sleep 300; }
helper_fails() { false; }
case ${STUB_SCENARIO:-} in
plain_fail) bootstrap_tmuxifier() { false; echo NOT-REACHED; } ;;
cmdsub_fail) bootstrap_tmuxifier() { local v; v=$(false); echo NOT-REACHED; } ;;
return_one) clone_repos() { return 1; } ;;
function_fail) clone_repos() { helper_fails; echo NOT-REACHED; } ;;
or_return) clone_repos() { helper_fails || return 3; } ;;
die) clone_repos() { die "boom from die"; } ;;
die_in_tailnet) setup_tailnet_ssh() { die "deliberate tailnet abort"; } ;;
die_in_agent_host) setup_agent_host() { die "deliberate agent host abort"; } ;;
quiet)
  bootstrap_tmuxifier() {
    local v
    v=$(false || true)
    (false) || true
    false || true
    helper_fails || true
    if helper_fails; then :; fi
    v=$( (false) 2>/dev/null) || true
    echo "QUIET-DONE"
  }
  ;;
optional_fail) install_steam() { false; echo STEP-FALSE-SUCCESS; } ;;
hold) clone_repos() { hold; } ;;
args_seen) clone_repos() { echo "SEEN SERVER=$OPT_SERVER AUR=$OPT_AUR SHELL=$SHELL"; } ;;
hold_fg) clone_repos() { hold_foreground; } ;;
optional_hold) install_steam() { hold_foreground; } ;;
stale)
  install_steam() { false; }
  setup_tailnet_ssh() { : "$UNSET_STUB_VARIABLE"; }
  ;;
prompts)
  clone_repos() {
    local answer
    confirm "Proceed?" && echo CONFIRM-YES
    read -rp "Name: " answer
    echo "GOT-$answer"
  }
  ;;
real_identity) setup_git_hooks() { echo AFTER-IDENTITY; } ;;
esac
EOF

cat >"$scratch/drive.py" <<'EOF'
import atexit, os, pty, re, select, shlex, shutil, signal, stat, subprocess, sys, time

scratch, tree, bash = sys.argv[1], sys.argv[2], shutil.which("bash")
failures = []

# Every process a case starts carries TMPDIR=<scratch>/tmp, so one scan finds what a failed case left behind. The inner
# run has its own session, which a kill of the outer process group misses.
def ours(pid):
    try:
        with open("/proc/%d/environ" % pid, "rb") as f:
            return (b"TMPDIR=" + (scratch + "/tmp").encode()) in f.read().split(b"\0")
    except OSError:
        return False


def parent_of(pid):
    try:
        with open("/proc/%d/stat" % pid) as f:
            return int(f.read().rsplit(")", 1)[1].split()[1])
    except (OSError, ValueError, IndexError):
        return 0


def has_sleeper(inner):
    """True once a sleep of ours runs under the inner run, directly or in the subshell of an optional step."""
    for entry in os.listdir("/proc"):
        if not entry.isdigit() or not ours(int(entry)):
            continue
        try:
            with open("/proc/%s/cmdline" % entry, "rb") as f:
                if not f.read().startswith(b"sleep\0"):
                    continue
        except OSError:
            continue
        parent = parent_of(int(entry))
        if parent == inner or parent_of(parent) == inner:
            return True
    return False


def reap_ours():
    for entry in os.listdir("/proc"):
        if entry.isdigit() and int(entry) != os.getpid() and ours(int(entry)):
            try:
                os.kill(int(entry), signal.SIGKILL)
            except OSError:
                pass


atexit.register(reap_ours)
# A TERM or Ctrl-C on the driver still runs the cleanup. A background job inherits SIGINT as ignored, so set it here.
for _sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
    signal.signal(_sig, lambda number, frame: sys.exit(128 + number))


def reset_signals():
    # An ignored signal stays ignored through exec, and bash cannot trap one that was ignored when it started, so a run
    # started from a background job (the merge run) would not see Ctrl-C.
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT):
        signal.signal(number, signal.SIG_DFL)


def fail(message):
    print("FAIL: " + message)
    failures.append(message)


def make_env(name, scenario="", extra=None, path=None):
    os.makedirs(scratch + "/tmp", exist_ok=True)
    home = os.path.join(scratch, "home-" + name)
    os.makedirs(home, exist_ok=True)
    env = {
        "HOME": home,
        "PATH": path or (scratch + "/stubs:/usr/bin:/bin"),
        "TERM": "dumb",
        "LANG": "C",
        "STUB_SCENARIO": scenario,
        # The mark file lives here, so a leftover shows up as a file.
        "TMPDIR": scratch + "/tmp",
    }
    env.update(extra or {})
    return env, home


def logs_in(home):
    state = os.path.join(home, ".local/state/dotfiles")
    return sorted(os.path.join(state, f) for f in os.listdir(state)) if os.path.isdir(state) else []


def run_plain(name, args, scenario="", stdin=b"", extra=None, path=None):
    env, home = make_env(name, scenario, extra, path)
    proc = subprocess.run([bash, tree + "/install.sh"] + args, input=stdin, env=env, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, timeout=60, preexec_fn=reset_signals)
    return proc.returncode, proc.stdout.decode(errors="replace"), home


class Tty:
    def __init__(self, name, args, scenario="", extra=None, path=None, shell=None, tree_dir=None):
        self.env, self.home = make_env(name, scenario, extra, path)
        self.out = ""
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            reset_signals()
            if shell:
                # An interactive shell with job control, like the owner's terminal: it hangs up its job on close.
                flags = ["-f", "-i"] if shell.endswith("zsh") else ["--norc", "--noprofile", "-i"]
                os.execve(shell, [shell] + flags, self.env)
            os.execve(bash, [bash, (tree_dir or tree) + "/install.sh"] + args, self.env)
        self.rc = None

    def pump(self, seconds):
        end = time.time() + seconds
        while time.time() < end and self.rc is None:
            ready, _, _ = select.select([self.fd], [], [], 0.1)
            if ready:
                try:
                    data = os.read(self.fd, 4096)
                except OSError:
                    data = b""
                if not data:
                    break
                self.out += data.decode(errors="replace")

    def expect(self, text, timeout=20):
        end = time.time() + timeout
        while text not in self.out and time.time() < end:
            self.pump(0.2)
        if text not in self.out:
            fail("never saw %r in %r" % (text, self.out[-300:]))
            return False
        return True

    def ready_pid(self, timeout=20):
        """Waits for a whole HOLD-READY <pid> line and for the step's sleep to run: a signal that lands while bash is
        still forking it is lost. Ends the run and returns None when either never comes."""
        end = time.time() + timeout
        while time.time() < end:
            match = re.search(r"HOLD-READY (\d+)\r?\n", self.out)
            if match and has_sleeper(int(match.group(1))):
                return int(match.group(1))
            self.pump(0.1)
        fail("no complete HOLD-READY line and running sleep in %r" % self.out[-300:])
        self.kill_group()
        return None

    def kill_group(self):
        try:
            os.killpg(self.pid, signal.SIGKILL)
        except OSError:
            pass
        try:
            os.waitpid(self.pid, 0)
        except OSError:
            pass
        self.rc = -9
        self.close()
        reap_ours()

    def send(self, data):
        os.write(self.fd, data)

    def signal(self, pid, sig):
        os.kill(int(pid), sig)

    def finish(self, timeout=20):
        end = time.time() + timeout
        while time.time() < end:
            self.pump(0.2)
            done, status = os.waitpid(self.pid, os.WNOHANG)
            if done:
                self.pump(0.3)
                self.rc = os.waitstatus_to_exitcode(status)
                self.close()
                return self.rc
        fail("timed out; output: %r" % self.out[-300:])
        try:
            os.killpg(self.pid, signal.SIGKILL)
        except OSError:
            pass
        os.waitpid(self.pid, 0)
        self.rc = -9
        self.close()
        reap_ours()
        return self.rc

    def close(self):
        try:
            os.close(self.fd)
        except OSError:
            pass

    def text(self):
        return self.out.replace("\r", "")


def count(text, needle):
    return text.count(needle)


def check(condition, message):
    if not condition:
        fail(message)


# ---- no terminal: bookkeeping and messages ----
rc, out, home = run_plain("ok", ["-y"])
check(rc == 0 and "Done!" in out, "plain -y run should finish: rc=%s %r" % (rc, out[-200:]))
check("Install stopped" not in out, "a clean run must not print a failure report")
check("No terminal" in out and not logs_in(home), "no terminal: run without a log and say so")

for scenario, needle, code in [("plain_fail", "bootstrap_tmuxifier", 1), ("cmdsub_fail", "bootstrap_tmuxifier", 1),
                               ("return_one", "clone_repos", 1), ("function_fail", "helper_fails", 1),
                               ("or_return", "clone_repos", 3)]:
    rc, out, home = run_plain(scenario, ["-y"], scenario)
    check(rc == code, "%s: exit code %s, wanted %s" % (scenario, rc, code))
    check(count(out, "Install stopped") == 1, "%s: expected one report, got %d: %r" % (scenario, count(out, "Install stopped"), out[-300:]))
    check(needle in out.split("Install stopped")[-1], "%s: report should name %r: %r" % (scenario, needle, out[-300:]))
    check("NOT-REACHED" not in out, "%s: the run went on after the failure" % scenario)
check("`false`" in run_plain("p", ["-y"], "plain_fail")[1], "the report names the failing command")

rc, out, home = run_plain("quiet", ["-y"], "quiet")
check(rc == 0 and "QUIET-DONE" in out and "Install stopped" not in out,
      "failures in ||, if, subshells and command substitutions stay quiet: rc=%s %r" % (rc, out[-300:]))

rc, out, home = run_plain("optional", ["-y"], "optional_fail")
check(rc == 0 and "Install stopped" not in out and "STEP-FALSE-SUCCESS" not in out and count(out, "Steam was not installed") == 1,
      "an optional step failure warns once and goes on without a report: rc=%s %r" % (rc, out[-300:]))

rc, out, home = run_plain("stale", ["-y"], "stale")
check(rc != 0 and "run_optional_step" not in out.split("Steam was not installed")[-1],
      "a tolerated optional failure is not blamed for a later stop: %r" % out[-300:])

for scenario, flags, text in [("die", ["-y"], "boom from die"), ("die_in_tailnet", ["-y"], "deliberate tailnet abort"),
                              ("die_in_agent_host", ["-y", "--agent-host"], "deliberate agent host abort")]:
    rc, out, home = run_plain(scenario, flags, scenario)
    check(rc == 1 and count(out, text) == 1 and "Install stopped" not in out,
          "%s: die prints once and the report adds nothing: rc=%s %r" % (scenario, rc, out[-300:]))

rc, out, home = run_plain("badflag", ["--nope"])
check(rc == 1 and count(out, "Unknown flag: --nope") == 1 and "Install stopped" not in out, "bad option: one message, rc 1: %r" % out)
rc, out, home = run_plain("help", ["--help"])
check(rc == 0 and "Usage: install.sh" in out and not logs_in(home), "--help prints usage, exits 0 and writes no log")

# ---- git identity: blank and end of input must not stop the install ----
for label, data in [("eof", b""), ("blank", b"\n"), ("blank_email", b"Some Name\n\n")]:
    rc, out, home = run_plain("ident-" + label, [], "real_identity", stdin=data)
    check(rc == 0 and "AFTER-IDENTITY" in out, "git identity %s must not stop the install: rc=%s %r" % (label, rc, out[-300:]))
    check(not os.path.exists(home + "/.config/git/identity"), "git identity %s writes nothing" % label)
rc, out, home = run_plain("ident-set", [], "real_identity", stdin=b"Some Name\nsome@example.org\n")
check(rc == 0 and "name = Some Name" in open(home + "/.config/git/identity").read(), "git identity is written when given")

# ---- signals with no terminal: sent straight to the run ----
for sig, code in [(signal.SIGINT, 130), (signal.SIGTERM, 143), (signal.SIGHUP, 129)]:
    env, home = make_env("sig" + sig.name, "hold")
    proc = subprocess.Popen([bash, tree + "/install.sh", "-y"], env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, start_new_session=True, preexec_fn=reset_signals)
    text = ""
    end = time.time() + 20
    while "HOLD-READY" not in text and time.time() < end:
        ready, _, _ = select.select([proc.stdout], [], [], 0.2)
        if ready:
            text += os.read(proc.stdout.fileno(), 4096).decode()
    # The sleep must run before the signal, or bash may lose it while forking.
    while not has_sleeper(proc.pid) and time.time() < end:
        time.sleep(0.05)
    proc.send_signal(sig)
    # The held sleep keeps the pipe open, so wait for the run itself, then end the group and read what is left.
    try:
        proc.wait(timeout=20)
    except subprocess.TimeoutExpired:
        fail("%s: the run did not stop" % sig.name)
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except OSError:
        pass
    reap_ours()
    text += proc.stdout.read().decode()
    check(proc.returncode == code, "%s: exit code %s, wanted %s" % (sig.name, proc.returncode, code))
    check(count(text, "interrupted by SIG%s" % sig.name[3:]) == 1 and count(text, "Install stopped") == 0,
          "%s: one interrupt message: %r" % (sig.name, text[-300:]))

# ---- seed_generated_defaults warns on a failed copy ----
seed_home = os.path.join(scratch, "seedhome")
os.makedirs(seed_home, exist_ok=True)
open(seed_home + "/.config", "w").write("a file where a directory must go\n")
open(tree + "/home/pkg/.config/x.template.conf", "w").write("x\n")
seed = subprocess.run(
    [bash, "-c", 'set -euo pipefail; source "$1/lib/common/output.sh"; DOTFILES_DIR="$1"; source "$1/lib/install/stow.sh"; '
                 'seed_generated_defaults pkg; echo AFTER', "_", tree],
    capture_output=True, env={"HOME": seed_home, "PATH": "/usr/bin:/bin"}, timeout=30, preexec_fn=reset_signals)
seed_out = (seed.stdout + seed.stderr).decode()
check(seed.returncode == 0 and "Could not seed default" in seed_out and "AFTER" in seed_out,
      "a failed seed warns and goes on: %r" % seed_out)

# ---- the re-exec under script ----
have_script = shutil.which("script", path=scratch + "/stubs:/usr/bin:/bin") is not None
if not have_script:
    print("note: script is missing here, skipping the logged-run cases")
else:
    # Ordinary run: exit 0, one log of mode 600, the message path points at it.
    t = Tty("logok", ["-y"])
    rc = t.finish()
    logs = logs_in(t.home)
    check(rc == 0 and len(logs) == 1, "logged run: rc=%s logs=%s out=%r" % (rc, logs, t.out[-200:]))
    if logs:
        check(stat.S_IMODE(os.stat(logs[0]).st_mode) == 0o600, "log mode is 600")
        check("Done!" in open(logs[0], errors="replace").read(), "the log holds the run")

    # Failure: code passes through, one report naming step, command and log path, also in the log.
    t = Tty("logfail", ["-y"], "plain_fail")
    rc = t.finish()
    logs = logs_in(t.home)
    text = t.text()
    check(rc == 1, "exit code passes through the re-exec: %s" % rc)
    check("without a report" not in text, "an ordinary failure gets no second report: %r" % text[-300:])
    check(count(text, "Install stopped") == 1 and "bootstrap_tmuxifier" in text and (logs and logs[0] in text),
          "one report with step and log path: %r" % text[-400:])
    check(logs and count(open(logs[0], errors="replace").read(), "Install stopped") == 1, "the report is in the log once")

    # die through the re-exec: once.
    t = Tty("logdie", ["-y"], "die")
    rc = t.finish()
    check(rc == 1 and count(t.text(), "boom from die") == 1 and "Install stopped" not in t.text() and "without a report" not in t.text(), "die once under script: %r" % t.text()[-300:])

    # Arguments reach the inner run: it sees --server and --no-aur.
    # The caller's SHELL reaches the steps too (set_default_shell reads it), not the bash that script runs.
    t = Tty("args", ["--server", "--no-aur"], "args_seen", extra={"SHELL": "/usr/bin/zsh"})
    rc = t.finish()
    check(rc == 0 and "SEEN SERVER=1 AUR=0 SHELL=/usr/bin/zsh" in t.text() and len(logs_in(t.home)) == 1,
          "flags reach the inner run: rc=%s %r" % (rc, t.text()[-300:]))
    # A checkout path with a space, quotes and a dollar sign survives the quoting.
    odd_tree = scratch + "/odd tree's \"x\" $y"
    shutil.copytree(tree, odd_tree)
    t = Tty("oddpath", ["-y"], tree_dir=odd_tree)
    rc = t.finish()
    check(rc == 0 and "Done!" in t.text() and len(logs_in(t.home)) == 1, "an odd checkout path survives the re-exec: rc=%s %r" % (rc, t.text()[-300:]))

    # The env guard: with it set there is no re-exec and no log.
    t = Tty("guard", ["-y"], extra={"INSTALL_LOGGED": "1"})
    rc = t.finish()
    check(rc == 0 and not logs_in(t.home), "INSTALL_LOGGED stops the re-exec")

    # --help and a bad option under a terminal.
    t = Tty("tty-help", ["--help"])
    check(t.finish() == 0 and not logs_in(t.home) and "Usage: install.sh" in t.text(), "--help on a terminal writes no log")
    # Typos prune nothing: five old logs stay through three typos.
    env, home = make_env("typos")
    state = os.path.join(home, ".local/state/dotfiles")
    os.makedirs(state)
    for i in range(5):
        open("%s/install-2020010100000%d.log" % (state, i), "w").write("old\n")
    t = Tty("typos", ["--nope"])
    check(t.finish() == 1 and count(t.text(), "Unknown flag: --nope") == 1 and "without a report" not in t.text(),
          "a typo on a terminal: rc 1, one message: %r" % t.text()[-200:])
    check(len(logs_in(home)) == 5 and all("2020" in p for p in logs_in(home)), "a typo writes no log and prunes none")

    # script missing: a PATH with the basic tools but no script.
    farm = os.path.join(scratch, "farm")
    os.makedirs(farm, exist_ok=True)
    for tool in ["date", "mktemp", "rm", "mkdir", "cat", "sleep", "dirname", "find", "grep", "sed", "awk", "stat", "env"]:
        found = shutil.which(tool, path="/usr/bin:/bin")
        if found and not os.path.exists(os.path.join(farm, tool)):
            os.symlink(found, os.path.join(farm, tool))
    t = Tty("noscript", ["-y"], path=farm + ":" + scratch + "/stubs")
    rc = t.finish()
    check(rc == 0 and "script (util-linux) not found" in t.text() and not logs_in(t.home), "script missing: warns and runs without a log: %r" % t.text()[-300:])

    # script that cannot start: it exits at once without running the command.
    bad = os.path.join(scratch, "badscript")
    os.makedirs(bad, exist_ok=True)
    with open(bad + "/script", "w") as f:
        f.write("#!/bin/sh\nexit 1\n")
    os.chmod(bad + "/script", 0o755)
    t = Tty("badscript", ["-y"], path=bad + ":" + scratch + "/stubs:/usr/bin:/bin")
    rc = t.finish()
    check(rc == 0 and "script could not start" in t.text() and "Done!" in t.text() and not logs_in(t.home),
          "script failing to start: warns, runs unlogged, leaves no log: rc=%s %r" % (rc, t.text()[-300:]))

    # Unwritable log directory.
    if os.geteuid() != 0:
        state = os.path.join(scratch, "ro-state")
        os.makedirs(state, exist_ok=True)
        os.chmod(state, 0o500)
        t = Tty("rolog", ["-y"], extra={"XDG_STATE_HOME": state})
        rc = t.finish()
        check(rc == 0 and "Cannot write a log" in t.text() and "Done!" in t.text(), "unwritable log dir: warns and runs: rc=%s %r" % (rc, t.text()[-300:]))
        os.chmod(state, 0o700)

    # Retention: five kept, newest of them is the new one.
    env, home = make_env("retain")
    state = os.path.join(home, ".local/state/dotfiles")
    os.makedirs(state)
    for i in range(7):
        open("%s/install-2020010100000%d.log" % (state, i), "w").write("old\n")
    t = Tty("retain", ["-y"])
    t.finish()
    logs = logs_in(t.home)
    check(len(logs) == 5, "retention keeps five logs, found %d" % len(logs))
    check(logs and "2020" not in os.path.basename(logs[-1]), "the new log is among those kept")
    check(logs and "install-20200101000000.log" not in [os.path.basename(p) for p in logs], "the oldest logs are gone")

    # Signals under the re-exec.
    def gone(pid, seconds=10):
        end = time.time() + seconds
        while time.time() < end:
            try:
                os.kill(pid, 0)
            except OSError:
                return True
            time.sleep(0.1)
        try:
            os.killpg(pid, signal.SIGKILL)
        except OSError:
            pass
        return False

    def hold_run(name, scenario="hold", extra_args=None):
        t = Tty(name, extra_args or ["-y"], scenario)
        pid = t.ready_pid()
        return (t, pid) if pid else (None, None)

    def report_once(t, label, text, rc_wanted):
        rc = t.finish()
        out = t.text()
        check(rc == rc_wanted and count(out, text) == 1 and "Install stopped" not in out and (text.startswith("ended") or "without a report" not in out),
              "%s: rc %s (wanted %s), %d reports on screen: %r" % (label, rc, rc_wanted, count(out, text), out[-300:]))
        logs = logs_in(t.home)
        log_text = open(logs[-1], errors="replace").read() if logs else ""
        check(logs and count(log_text, text) == 1, "%s: the log holds the report once: %r" % (label, log_text[-300:]))

    # INSTALL_SILENT_EXIT_CTRLC_REPEAT repeats the Ctrl-C cases, to look for a race.
    for attempt in range(int(os.environ.get("INSTALL_SILENT_EXIT_CTRLC_REPEAT", "1"))):
        for scenario in ["hold", "hold_fg", "optional_hold"]:
            t, inner = hold_run("ctrlc-%s-%d" % (scenario, attempt), scenario)
            if t:
                t.send(b"\x03")
                report_once(t, "Ctrl-C (%s)" % scenario, "interrupted by SIGINT", 130)
                if scenario == "optional_hold":
                    check("install_steam" in t.text(), "an interrupt names the optional step: %r" % t.text()[-300:])
    # The whole process group, as a logout sends it, while a foreground child blocks.
    t, inner = hold_run("group-term", "hold_fg")
    if t:
        os.killpg(t.pid, signal.SIGTERM)
        report_once(t, "TERM to the group", "interrupted by SIGTERM", 143)
    # The inner run only (an asynchronous hold, since a foreground child defers the trap).
    t, inner = hold_run("inner-term")
    if t:
        t.signal(inner, signal.SIGTERM)
        report_once(t, "TERM to the inner run", "interrupted by SIGTERM", 143)

    # A signal to script alone: script exits 0, the outer run reports, fails with 1 and ends the step.
    t, inner = hold_run("script-alone", "hold_fg")
    if t:
        children = open("/proc/%d/task/%d/children" % (t.pid, t.pid)).read().split()
        if children:
            os.kill(int(children[0]), signal.SIGTERM)
            report_once(t, "TERM to script alone", "ended without a report", 1)
            check(gone(inner), "TERM to script alone: the step is still running")
        else:
            fail("no child of the outer shell to signal")
            t.kill_group()

    # Killed outright: the outer shell reports, since the inner run could not.
    t, inner = hold_run("kill9")
    if t:
        t.signal(inner, signal.SIGKILL)
        rc = t.finish()
        check(rc == 137 and count(t.text(), "without a report") == 1, "SIGKILL on the inner run: reported once: rc=%s %r" % (rc, t.text()[-300:]))

    # Closing the terminal under an interactive shell, which hangs up its job. The step blocks in a foreground child.
    # INSTALL_SILENT_EXIT_CLOSE_REPEAT repeats it, to look for a race.
    for shell_name in ["bash", "zsh"]:
        shell = shutil.which(shell_name)
        if not shell:
            print("note: %s is missing here, skipping its terminal close case" % shell_name)
            continue
        for attempt in range(int(os.environ.get("INSTALL_SILENT_EXIT_CLOSE_REPEAT", "1"))):
            t = Tty("close-%s-%d" % (shell_name, attempt), [], "hold_fg", shell=shell)
            t.send(("%s %s -y\n" % (shlex.quote(bash), shlex.quote(tree + "/install.sh"))).encode())
            pid = t.ready_pid()
            if not pid:
                continue
            os.close(t.fd)
            end = time.time() + 10
            log_text = ""
            while time.time() < end and "interrupted by SIGHUP" not in log_text:
                logs = logs_in(t.home)
                log_text = open(logs[-1], errors="replace").read() if logs else ""
                time.sleep(0.1)
            check(count(log_text, "interrupted by SIGHUP") == 1, "%s: terminal close leaves one report in the log: %r" % (shell_name, log_text[-300:]))
            check(gone(pid), "%s: the install is still running after the terminal closed" % shell_name)
            t.kill_group()

    check(os.listdir(scratch + "/tmp") == [], "no mark file is left behind: %r" % os.listdir(scratch + "/tmp"))

    # Prompts work under the re-exec.
    t = Tty("prompts", [], "prompts")
    if t.expect("Proceed?"):
        t.send(b"y\n")
        if t.expect("Name:"):
            t.send(b"bob smith\n")
    rc = t.finish()
    check(rc == 0 and "CONFIRM-YES" in t.text() and "GOT-bob smith" in t.text(), "confirm and read work under the re-exec: rc=%s %r" % (rc, t.text()[-300:]))

print("python: %d failure(s), logged-run cases %s" % (len(failures), "ran" if have_script else "skipped"))
sys.exit(1 if failures else 0)
EOF
# python runs in the background so a TERM on this script reaches it and its cleanup runs.
python3 -I "$scratch/drive.py" "$scratch" "$tree" &
driver=$!
trap 'kill "$driver" 2>/dev/null; wait "$driver"; exit 143' TERM HUP INT
wait "$driver" || failures=$((failures + 1))

if [[ $failures -ne 0 ]]; then
  echo "$failures failure group(s)"
  exit 1
fi
echo "ok: the install reports every stop, keeps a log and passes its exit code through"
