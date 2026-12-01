#!/usr/bin/env bash
# Runs scripts/window-cwd against a stubbed `tmux` and real throwaway processes on a pty: the tmux client is picked by
# tty before the title, and the `tmux: client` process is never named as an app.
set -u
here=$(cd "$(dirname "$0")" && pwd)
exec python3 -I - "$here/../../.config/quickshell/scripts/window-cwd" <<'PY'
import ctypes, os, pty, signal, subprocess, sys, tempfile, time

script = os.path.realpath(sys.argv[1])
work = tempfile.mkdtemp()
stub_dir = os.path.join(work, "bin")
os.mkdir(stub_dir)
clients_file = os.path.join(work, "clients")
# list-clients prints whatever the test wrote, in window-cwd's format: client_pid, session, path, pane_pid, client_tty.
with open(os.path.join(stub_dir, "tmux"), "w") as f:
    f.write('#!/bin/sh\n[ "$1" = list-clients ] && cat "%s"\nexit 0\n' % clients_file)
os.chmod(os.path.join(stub_dir, "tmux"), 0o755)
env = dict(os.environ, PATH=stub_dir + ":" + os.environ["PATH"], XDG_RUNTIME_DIR=work)

def run_script(window_pid, title):
    return subprocess.run([script, str(window_pid), title, "1"], env=env, capture_output=True, text=True, timeout=20).stdout.strip()

def read_line(fd):
    buf = b""
    while not buf.endswith(b"\n"):
        buf += os.read(fd, 1)
    return buf.decode().strip()

failed = 0
total = 0
def check(name, got, want):
    global failed, total
    total += 1
    if got != want:
        failed += 1
        print("FAIL %s\n  want: %r\n  got:  %r" % (name, want, got))

windows = []
def spawn_window(body):
    pid, fd = pty.fork()
    if pid == 0:
        body()
        os._exit(0)
    windows.append(pid)
    return pid, fd

# Two tmux clients under one window pid, the first one on another tty, and a title naming neither session.
def two_clients():
    os.execvp("bash", ["bash", "-c", "sleep 60 & echo $!; sleep 60 & echo $!; wait"])
pid, fd = spawn_window(two_clients)
other_client, own_client = int(read_line(fd)), int(read_line(fd))
tty = subprocess.run(["ps", "-o", "tty=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
with open(clients_file, "w") as f:
    f.write("%d\ta\t/tmp/other\t%d\t/dev/pts/99999\n" % (other_client, other_client))
    f.write("%d\tb\t/tmp/own\t%d\t/dev/%s\n" % (own_client, own_client, tty))
check("client on the window's tty wins over a title that matches neither", run_script(pid, "unrelated"), "/tmp/own")

def write_clients(*rows):
    with open(clients_file, "w") as f:
        for row in rows:
            f.write("%d\t%s\t%s\t%d\t%s\n" % row)

# Plain `tmux attach` from the window's shell: one client, a child of the window on its tty.
write_clients((own_client, "b", "/tmp/own", own_client, "/dev/" + tty))
check("a sole client on the window's tty is picked whatever the title", run_script(pid, "unrelated"), "/tmp/own")
# Clients that merely descend from the window pid (no tty match) rank equal, so the title decides.
write_clients((other_client, "a", "/tmp/a", other_client, "/dev/pts/99998"), (own_client, "b", "/tmp/b", own_client, "/dev/pts/99999"))
check("the title picks between clients of equal rank", run_script(pid, "b"), "/tmp/b")
check("the title picks the other client too", run_script(pid, "Tmux a"), "/tmp/a")
# No title match and no better rank: no tmux path, rather than a guess between the two.
check("ambiguous clients give no answer", run_script(pid, "unrelated"), "")
# The title, with its layout prefix and the program after the session name, picks the session.
write_clients((other_client, "Other", "/tmp/other", other_client, "/dev/pts/99999"), (own_client, "Config", "/tmp/config", own_client, "/dev/pts/99998"))
check("title 'Tmux <session> <program>' picks that session's client", run_script(pid, "Tmux Config nvim"), "/tmp/config")
check("title '<session> <program>' picks that session's client", run_script(pid, "Config nvim"), "/tmp/config")

# Session names that start alike: the longest one that fits the title wins, whichever client is listed first.
write_clients((other_client, "Dev", "/tmp/dev", other_client, "/dev/pts/99999"), (own_client, "Dev tools", "/tmp/dev_tools", own_client, "/dev/pts/99998"))
check("'Dev tools nvim' picks session 'Dev tools', not 'Dev'", run_script(pid, "Dev tools nvim"), "/tmp/dev_tools")
check("'Dev nvim' still picks session 'Dev'", run_script(pid, "Dev nvim"), "/tmp/dev")

# A program named like a longer session must not outrank the session the title starts with.
write_clients((other_client, "Dev", "/tmp/dev", other_client, "/dev/pts/99999"), (own_client, "claude", "/tmp/claude", own_client, "/dev/pts/99998"))
check("title 'Dev claude' picks session 'Dev', not a session named after the program", run_script(pid, "Dev claude"), "/tmp/dev")

# A window whose only child shell is the tmux client process: its comm is `tmux: client`, which is not an app.
open(clients_file, "w").close()
cwd = os.path.join(work, "client_cwd")
os.mkdir(cwd)
def client_with_child():
    ctypes.CDLL(None).prctl(15, b"tmux: client")
    if os.fork() == 0:
        os.chdir(cwd)
        os.execvp("sleep", ["sleep", "60"])
    time.sleep(60)
pid, fd = spawn_window(client_with_child)
time.sleep(0.5)
check("tmux: client is not named as an app", run_script(pid, "t"), os.path.realpath(cwd))

# Yazi publishes its folder as <start ticks>\n<path> in $XDG_RUNTIME_DIR/yazi-cwd-<pid>; the file counts only for the
# process whose start time it holds. The "yazi" comm is set with prctl, and the cwd stays elsewhere so a fallback shows.
def start_ticks_of(pid):
    with open("/proc/%d/stat" % pid) as f:
        stat = f.read()
    return stat[stat.rindex(") ") + 2:].split()[19]

yazi_cwd = os.path.join(work, "yazi_real_cwd")
os.mkdir(yazi_cwd)
# The window's only child is the "shell" and also the foreground process group of the window's tty, so describe()
# names it. Returns (window pid, that child's pid).
def yazi_window(comm=b"yazi"):
    def body():
        child = os.fork()
        if child == 0:
            os.setpgid(0, 0)
            signal.signal(signal.SIGTTOU, signal.SIG_IGN)
            os.tcsetpgrp(0, os.getpid())
            ctypes.CDLL(None).prctl(15, comm)
            os.chdir(yazi_cwd)
            print(os.getpid(), flush=True)
            time.sleep(60)
            os._exit(0)
        time.sleep(60)
    window, fd = spawn_window(body)
    return window, int(read_line(fd))
def publish(pid, text):
    with open(os.path.join(work, "yazi-cwd-%d" % pid), "w") as f:
        f.write(text)
def yazi_answer(window, pid, text):
    publish(pid, text)
    return run_script(window, "t")

win, ypid = yazi_window()
ticks = start_ticks_of(ypid)
check("yazi: matching start shows the published folder", yazi_answer(win, ypid, ticks + "\n/tmp/pub"), "app:yazi\n/tmp/pub")
check("yazi: a path with spaces", yazi_answer(win, ypid, ticks + "\n/tmp/a b  c"), "app:yazi\n/tmp/a b  c")
check("yazi: a path with a newline is kept whole", yazi_answer(win, ypid, ticks + "\n/tmp/a\nb"), "app:yazi\n/tmp/a\nb")
check("yazi: a mismatched start (reused pid) falls back to the cwd", yazi_answer(win, ypid, "1\n/tmp/pub"), "app:yazi\n" + yazi_cwd)
os.remove(os.path.join(work, "yazi-cwd-%d" % ypid))
check("yazi: no file falls back to the cwd", run_script(win, "t"), "app:yazi\n" + yazi_cwd)
check("yazi: the old path-only format falls back to the cwd", yazi_answer(win, ypid, "/tmp/old"), "app:yazi\n" + yazi_cwd)
check("yazi: a start line with no path falls back to the cwd", yazi_answer(win, ypid, ticks + "\n"), "app:yazi\n" + yazi_cwd)
check("yazi: an empty file falls back to the cwd", yazi_answer(win, ypid, ""), "app:yazi\n" + yazi_cwd)
# A comm with spaces and ')' must not shift the stat fields, in the reader's start time or its foreground lookup.
swin, spid = yazi_window(b"a) b (c 1 2")
check("a comm with spaces and ')' is still read from the right fields", run_script(swin, "t"), "app:a) b (c 1 2\n" + yazi_cwd)

for w in windows:
    try:
        os.killpg(w, signal.SIGKILL)
    except OSError:
        pass
print("%d/%d passed" % (total - failed, total))
sys.exit(1 if failed else 0)
PY
