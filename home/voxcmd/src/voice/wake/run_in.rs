//! the child that runs a captured run-in, `voxcmd internal wake-command` (`wake_command.rs` holds the contract)
//!
//! One at a time, on a worker thread that alone waits for it and ends it. It may be ended until its byte that says the
//! command begins; after that the listener is free and the child lives as long as its command does. It is detached (its
//! own session), so a signal to the listener's group misses it, but it stays in the unit's cgroup: stopping the unit
//! ends it, with any picker or session it holds open. The action it runs starts in a scope of its own (`crate::scope`)
//! and outlives the unit.
use super::listen::{voxcmd_command, wait_within};
use crate::ask;
use crate::debug::debug;
use crate::paths;
use crate::voice::autostop::settings::Settings;
use crate::voice::capture::private_audio_file;
use std::ffi::{OsStr, OsString};
use std::io::Read;
use std::os::fd::AsRawFd;
use std::os::unix::process::CommandExt;
use std::process::{Child, ChildStdout, Command, Stdio};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Receiver, RecvTimeoutError, TryRecvError, channel};
use std::time::{Duration, Instant};

/// From the start to the byte or the exit. The child has limits of its own (13 s without its hooks'), so this is for
/// one that hangs.
const BEGIN_LIMIT: Duration = Duration::from_secs(20);
/// After a TERM, before the KILL: a TERM ends the hook it runs, a KILL does not.
const TERM_GRACE: Duration = Duration::from_secs(2);
const POLL: Duration = Duration::from_millis(20);
/// `wake_command::Ended::WakeWordAlone`.
const WAKE_WORD_ALONE: i32 = 5;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum End {
    /// Its command began: it is nobody's to end or wait for any more.
    Began,
    /// The wake word and nothing after it.
    WakeWordAlone,
    /// No command, a failure, the time limit, or ended here.
    Nothing,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct RunInEnd {
    pub end: End,
    /// Which stream the audio came from, as a confirmation's verdict says.
    pub generation: u64,
    pub started_at: f64,
}

/// What a run-in needs from outside the audio loop.
pub trait RunIns {
    /// Auto-stop's settings, none when they cannot be read.
    fn settings(&self) -> Option<Settings>;
    /// The open picker or card, as `wake-command` takes it.
    fn open_pick(&self) -> String;
    /// Whether Stop Voice was pressed since the last call.
    fn stop_voice_pressed(&mut self) -> bool;
    /// From `start` until the command begins or the child is gone.
    fn busy(&self) -> bool;
    fn start(&mut self, wav: Vec<u8>, pick: String, generation: u64, started_at: f64);
    fn take_end(&mut self) -> Option<RunInEnd>;
    /// Ends the child unless its command has begun. `busy` until it is gone.
    fn cancel(&mut self);
    /// `cancel`, and waits for it.
    fn finish(&mut self);
}

struct Current {
    ended: Receiver<End>,
    cancel: Arc<AtomicBool>,
    generation: u64,
    started_at: f64,
}

pub struct RunInWorker {
    program: OsString,
    current: Option<Current>,
}

impl RunInWorker {
    pub fn new() -> Self {
        // Left by an earlier process with this pid.
        let _ = std::fs::remove_file(own_flag());
        Self {
            program: voxcmd_command(),
            current: None,
        }
    }
}

/// Stop Voice flags this process with it, as it does a sequence (`stop.rs`).
fn own_flag() -> std::path::PathBuf {
    paths::discard_flag(std::process::id())
}

impl Drop for RunInWorker {
    fn drop(&mut self) {
        let _ = std::fs::remove_file(own_flag());
    }
}

impl RunIns for RunInWorker {
    fn settings(&self) -> Option<Settings> {
        Settings::load().ok()
    }

    fn open_pick(&self) -> String {
        ask::read_pending().map_or_else(|| "-".to_string(), |pick| ask::PickId::of(&pick).encode())
    }

    fn stop_voice_pressed(&mut self) -> bool {
        std::fs::remove_file(own_flag()).is_ok()
    }

    fn busy(&self) -> bool {
        self.current.is_some()
    }

    fn start(&mut self, wav: Vec<u8>, pick: String, generation: u64, started_at: f64) {
        let cancel = Arc::new(AtomicBool::new(false));
        let (sender, ended) = channel();
        let program = self.program.clone();
        let cancelled = Arc::clone(&cancel);
        let spawned = std::thread::Builder::new().name("run-in".into()).spawn(move || {
            let (end, child) = run(&program, wav, &pick, &cancelled, BEGIN_LIMIT);
            let _ = sender.send(end);
            if let Some(mut child) = child {
                // Only reaped. Its stdout stays open meanwhile: what its command left running may hold it.
                let _ = child.wait();
            }
        });
        if spawned.is_ok() {
            self.current = Some(Current {
                ended,
                cancel,
                generation,
                started_at,
            });
        }
    }

    fn take_end(&mut self) -> Option<RunInEnd> {
        let current = self.current.as_ref()?;
        let end = match current.ended.try_recv() {
            Ok(end) => end,
            Err(TryRecvError::Empty) => return None,
            // The worker panicked.
            Err(TryRecvError::Disconnected) => End::Nothing,
        };
        let current = self.current.take()?;
        // A Stop Voice that came after the worker's own check must still win over a bare wake word.
        let end = if end == End::WakeWordAlone && current.cancel.load(Ordering::SeqCst) {
            End::Nothing
        } else {
            end
        };
        Some(RunInEnd {
            end,
            generation: current.generation,
            started_at: current.started_at,
        })
    }

    fn cancel(&mut self) {
        if let Some(current) = &self.current {
            current.cancel.store(true, Ordering::SeqCst);
        }
    }

    fn finish(&mut self) {
        self.cancel();
        if let Some(current) = self.current.take()
            && current
                .ended
                .recv_timeout(TERM_GRACE + STOPPED_LIMIT + Duration::from_secs(1))
                == Err(RecvTimeoutError::Timeout)
        {
            debug("wake: the run-in's child did not end");
        }
    }
}

/// Runs the child until it begins its command or is gone. A child that began comes back for its caller to reap.
fn run(program: &OsStr, wav: Vec<u8>, pick: &str, cancel: &AtomicBool, limit: Duration) -> (End, Option<Child>) {
    if cancel.load(Ordering::SeqCst) {
        return (End::Nothing, None);
    }
    let mut child = match spawn(program, &wav, pick) {
        Ok(child) => child,
        Err(error) => {
            debug(&format!("wake: run-in could not run ({error})"));
            return (End::Nothing, None);
        }
    };
    drop(wav);
    let mut began = BeganPipe(child.stdout.take());
    let end = wait_for_begin(&mut child, &mut began, cancel, limit);
    child.stdout = began.0;
    let child = (end == End::Began).then_some(child);
    (end, child)
}

/// The memfd is the child's alone once this returns: `command`, which holds the listener's descriptor, is dropped.
fn spawn(program: &OsStr, wav: &[u8], pick: &str) -> std::io::Result<Child> {
    let audio = private_audio_file(wav)?;
    let mut command = Command::new(program);
    command
        .args(["internal", "wake-command", pick])
        .stdin(Stdio::from(audio))
        .stdout(Stdio::piped())
        .stderr(Stdio::null());
    // SAFETY: setsid is async-signal-safe and touches only the child.
    unsafe {
        command.pre_exec(|| {
            libc::setsid();
            Ok(())
        });
    }
    command.spawn()
}

/// Never reads to the end of the pipe: what the child leaves running may hold it open.
fn wait_for_begin(child: &mut Child, began: &mut BeganPipe, cancel: &AtomicBool, limit: Duration) -> End {
    let deadline = Instant::now() + limit;
    loop {
        // The exit is looked at first: a byte written just before it is in the pipe by then.
        let exited = match child.try_wait() {
            Ok(exited) => exited,
            Err(_) => return End::Nothing,
        };
        if began.came(if exited.is_some() { Duration::ZERO } else { POLL }) {
            return End::Began;
        }
        if let Some(status) = exited {
            debug(&format!("wake: run-in exit {:?}", status.code()));
            return match status.code() {
                Some(WAKE_WORD_ALONE) if !cancel.load(Ordering::SeqCst) => End::WakeWordAlone,
                _ => End::Nothing,
            };
        }
        let cancelled = cancel.load(Ordering::SeqCst);
        if cancelled || Instant::now() >= deadline {
            debug(if cancelled {
                "wake: run-in ended"
            } else {
                "wake: run-in timed out"
            });
            return end_before_it_begins(child, began, &|| {});
        }
    }
}

struct BeganPipe(Option<ChildStdout>);

impl BeganPipe {
    /// Whether the byte has come, waiting up to `limit` for it.
    fn came(&mut self, limit: Duration) -> bool {
        let Some(stdout) = self.0.as_mut() else {
            std::thread::sleep(limit);
            return false;
        };
        let mut watched = libc::pollfd {
            fd: stdout.as_raw_fd(),
            events: libc::POLLIN,
            revents: 0,
        };
        let millis = limit.as_millis().min(i32::MAX as u128) as libc::c_int;
        // SAFETY: one valid pollfd that lives on this stack for the call.
        if unsafe { libc::poll(&raw mut watched, 1, millis) } <= 0 {
            return false;
        }
        match stdout.read(&mut [0u8; 1]) {
            Ok(count) if count > 0 => true,
            Err(error) if error.kind() == std::io::ErrorKind::Interrupted => false,
            // Closed without it. Polling it on would spin.
            _ => {
                self.0 = None;
                false
            }
        }
    }
}

/// How long a SIGSTOP gets to take hold.
const STOPPED_LIMIT: Duration = Duration::from_millis(500);

/// Ends the child, unless its byte came. It is stopped for that look: without it the byte could come between the look
/// and the TERM, which would end a command that began.
///
/// `after_look` runs in that window; it is empty outside the test that drives it.
fn end_before_it_begins(child: &mut Child, began: &mut BeganPipe, after_look: &dyn Fn()) -> End {
    let pid = child.id() as libc::pid_t;
    // SAFETY (the kills here): signals the child this thread spawned and has not reaped, or the group it leads.
    unsafe { libc::kill(pid, libc::SIGSTOP) };
    wait_until_stopped(pid);
    if began.came(Duration::ZERO) {
        unsafe { libc::kill(pid, libc::SIGCONT) };
        return End::Began;
    }
    after_look();
    unsafe {
        libc::kill(-pid, libc::SIGTERM);
        libc::kill(-pid, libc::SIGCONT);
    }
    wait_within(child, TERM_GRACE);
    End::Nothing
}

/// Returns once the child is stopped or gone, or after `STOPPED_LIMIT`. Reaps nothing.
fn wait_until_stopped(pid: libc::pid_t) {
    let deadline = Instant::now() + STOPPED_LIMIT;
    while Instant::now() < deadline {
        // SAFETY: waitid fills the zeroed siginfo and, with WNOWAIT, leaves the child's state as it is.
        let changed = unsafe {
            let mut info: libc::siginfo_t = std::mem::zeroed();
            let options = libc::WSTOPPED | libc::WEXITED | libc::WNOWAIT | libc::WNOHANG;
            libc::waitid(libc::P_PID, pid as libc::id_t, &raw mut info, options) != 0 || info.si_pid() == pid
        };
        if changed {
            return;
        }
        std::thread::sleep(Duration::from_millis(1));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ask::executable;
    use std::path::PathBuf;

    struct Stub {
        dir: tempfile::TempDir,
    }

    impl Stub {
        /// A stand-in for voxcmd, a shell script with `$DIR` its directory.
        fn new(body: &str) -> Self {
            let dir = tempfile::tempdir().unwrap();
            let script = format!("#!/bin/sh\nDIR='{}'\n{body}\n", dir.path().display());
            executable::write_executable(&dir.path().join("stub"), &script);
            Self { dir }
        }

        fn path(&self, name: &str) -> PathBuf {
            self.dir.path().join(name)
        }

        fn run(&self, cancel: &AtomicBool, limit: Duration) -> (End, Option<Child>) {
            run(self.path("stub").as_os_str(), vec![7; 500_000], "a pick", cancel, limit)
        }

        fn ends(&self) -> End {
            let (end, child) = self.run(&AtomicBool::new(false), LONG);
            if let Some(mut child) = child {
                kill_group(&mut child);
            }
            end
        }

        fn pid_in(&self, name: &str) -> i32 {
            let read = || std::fs::read_to_string(self.path(name)).ok()?.trim().parse().ok();
            assert!(within(5.0, || read().is_some()), "{name} never came");
            read().unwrap()
        }
    }

    const LONG: Duration = Duration::from_secs(10);

    fn within(secs: f64, done: impl Fn() -> bool) -> bool {
        let deadline = Instant::now() + Duration::from_secs_f64(secs);
        while !done() {
            if Instant::now() >= deadline {
                return false;
            }
            std::thread::sleep(Duration::from_millis(5));
        }
        true
    }

    /// The state letter of a process, none once it is gone.
    fn state_of(pid: i32) -> Option<char> {
        let stat = std::fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
        stat.rsplit_once(')')?.1.trim_start().chars().next()
    }

    fn gone(pid: i32) -> bool {
        matches!(state_of(pid), None | Some('Z'))
    }

    fn kill_group(child: &mut Child) {
        // SAFETY: signals the group of a child this test spawned.
        unsafe { libc::kill(-(child.id() as libc::pid_t), libc::SIGKILL) };
        let _ = child.wait();
    }

    #[test]
    fn only_the_wake_word_alone_starts_a_recording() {
        for (body, end) in [
            ("exit 5", End::WakeWordAlone),
            ("exit 1", End::Nothing),
            ("exit 2", End::Nothing),
            ("exit 4", End::Nothing),
            ("kill -KILL $$", End::Nothing),
            ("printf b; exit 0", End::Began),
            // What comes after the byte is not the listener's.
            ("printf b; exit 5", End::Began),
            ("exit 0", End::Nothing),
            ("exec >&-; sleep 0.2; exit 5", End::WakeWordAlone),
        ] {
            assert_eq!(Stub::new(body).ends(), end, "{body}");
        }
    }

    #[test]
    fn it_gets_the_recording_the_pick_and_a_session_of_its_own() {
        let stub = Stub::new(
            r#"printf '%s\n' "$*" >"$DIR/args"; head -c 5 >"$DIR/audio"; ps -o sid= -p $$ >"$DIR/sid"; echo $$ >"$DIR/pid"; exit 1"#,
        );
        assert_eq!(stub.ends(), End::Nothing);
        assert_eq!(
            std::fs::read_to_string(stub.path("args")).unwrap(),
            "internal wake-command a pick\n"
        );
        assert_eq!(std::fs::read(stub.path("audio")).unwrap(), [7; 5]);
        assert_eq!(stub.pid_in("sid"), stub.pid_in("pid"));
    }

    #[test]
    fn a_child_that_never_reads_the_recording_does_not_hold_the_listener() {
        let started = Instant::now();
        assert_eq!(Stub::new("exec <&-; exit 1").ends(), End::Nothing);
        assert!(started.elapsed() < Duration::from_secs(3));
    }

    #[test]
    fn a_pipe_something_else_still_holds_does_not_delay_the_answer() {
        let stub = Stub::new(r#"sleep 30 & echo $! >"$DIR/holder"; exit 5"#);
        let started = Instant::now();
        assert_eq!(stub.ends(), End::WakeWordAlone);
        assert!(started.elapsed() < Duration::from_secs(5));
        // SAFETY: ends the sleep this test's stub left.
        unsafe { libc::kill(stub.pid_in("holder"), libc::SIGKILL) };
    }

    #[test]
    fn the_byte_frees_the_listener_while_the_command_goes_on() {
        let stub = Stub::new(r#"printf b; echo $$ >"$DIR/pid"; sleep 1; : >"$DIR/done""#);
        let started = Instant::now();
        let (end, child) = stub.run(&AtomicBool::new(false), LONG);
        assert_eq!(end, End::Began);
        assert!(started.elapsed() < Duration::from_millis(900));
        assert!(within(5.0, || stub.path("done").exists()));
        child.unwrap().wait().unwrap();
    }

    #[test]
    fn no_limit_cuts_a_command_that_began() {
        let stub = Stub::new(r#"printf b; sleep 0.6; : >"$DIR/done""#);
        let (end, child) = stub.run(&AtomicBool::new(false), Duration::from_millis(300));
        assert_eq!(end, End::Began);
        child.unwrap().wait().unwrap();
        assert!(stub.path("done").exists());
    }

    #[test]
    fn one_that_hangs_is_ended_with_its_group() {
        let stub = Stub::new(r#"sleep 30 & echo $! >"$DIR/grandchild"; echo $$ >"$DIR/pid"; wait"#);
        let (end, child) = stub.run(&AtomicBool::new(false), Duration::from_millis(400));
        assert_eq!((end, child.is_none()), (End::Nothing, true));
        for name in ["pid", "grandchild"] {
            let pid = stub.pid_in(name);
            assert!(within(2.0, || gone(pid)), "{name} lives");
        }
    }

    #[test]
    fn a_cancel_before_the_byte_ends_it() {
        let stub = Stub::new(r#"echo $$ >"$DIR/pid"; sleep 30"#);
        let cancel = AtomicBool::new(false);
        let (end, _) = std::thread::scope(|scope| {
            let running = scope.spawn(|| stub.run(&cancel, LONG));
            stub.pid_in("pid");
            cancel.store(true, Ordering::SeqCst);
            running.join().unwrap()
        });
        assert_eq!(end, End::Nothing);
        assert!(gone(stub.pid_in("pid")));
    }

    #[test]
    fn one_that_ignores_the_term_is_killed_after_the_grace() {
        let stub = Stub::new(r#"trap '' TERM; echo $$ >"$DIR/pid"; while :; do sleep 0.05; done"#);
        let started = Instant::now();
        let (end, _) = stub.run(&AtomicBool::new(false), Duration::from_millis(300));
        assert_eq!(end, End::Nothing);
        assert!(gone(stub.pid_in("pid")));
        assert!(started.elapsed() < TERM_GRACE + Duration::from_secs(2));
    }

    #[test]
    fn a_cancel_before_the_spawn_runs_nothing() {
        let stub = Stub::new(r#": >"$DIR/ran""#);
        let (end, child) = run(
            stub.path("stub").as_os_str(),
            vec![0; 8],
            "-",
            &AtomicBool::new(true),
            LONG,
        );
        assert_eq!((end, child.is_none()), (End::Nothing, true));
        assert!(!stub.path("ran").exists());
    }

    #[test]
    fn a_byte_not_yet_read_when_the_cancel_comes_keeps_the_command() {
        let stub = Stub::new(r#"printf b; : >"$DIR/begun"; sleep 0.5; : >"$DIR/done""#);
        let mut child = spawn(stub.path("stub").as_os_str(), &[0; 8], "-").unwrap();
        let mut began = BeganPipe(child.stdout.take());
        assert!(within(5.0, || stub.path("begun").exists()));
        assert_eq!(end_before_it_begins(&mut child, &mut began, &|| {}), End::Began);
        child.wait().unwrap();
        assert!(stub.path("done").exists(), "the command was cut or left stopped");
    }

    #[test]
    fn it_cannot_begin_between_the_look_for_the_byte_and_the_term() {
        let stub =
            Stub::new(r#"echo $$ >"$DIR/pid"; until [ -e "$DIR/go" ]; do sleep 0.01; done; printf b; : >"$DIR/ran""#);
        let mut child = spawn(stub.path("stub").as_os_str(), &[0; 8], "-").unwrap();
        let mut began = BeganPipe(child.stdout.take());
        stub.pid_in("pid");
        let end = end_before_it_begins(&mut child, &mut began, &|| {
            std::fs::write(stub.path("go"), "").unwrap();
            std::thread::sleep(Duration::from_millis(300));
        });
        assert_eq!(end, End::Nothing);
        assert!(!stub.path("ran").exists(), "a command that began was ended");
    }

    #[test]
    fn the_term_is_heard_at_once_so_a_hook_ends_with_it() {
        let stub =
            Stub::new(r#"trap ': >"$DIR/heard"; exit 4' TERM; echo $$ >"$DIR/pid"; while :; do sleep 0.02; done"#);
        let mut child = spawn(stub.path("stub").as_os_str(), &[0; 8], "-").unwrap();
        let mut began = BeganPipe(child.stdout.take());
        stub.pid_in("pid");
        let started = Instant::now();
        end_before_it_begins(&mut child, &mut began, &|| {});
        assert!(stub.path("heard").exists());
        assert!(started.elapsed() < TERM_GRACE);
    }

    #[test]
    fn an_exit_5_that_a_cancel_overtook_starts_nothing() {
        for (cancelled, end) in [(true, End::Nothing), (false, End::WakeWordAlone)] {
            let stub = Stub::new("exit 5");
            let mut child = spawn(stub.path("stub").as_os_str(), &[0; 8], "-").unwrap();
            let mut began = BeganPipe(child.stdout.take());
            assert!(within(5.0, || gone(child.id() as i32)));
            assert_eq!(
                wait_for_begin(&mut child, &mut began, &AtomicBool::new(cancelled), LONG),
                end
            );
        }
    }

    /// The command writes its file right after the byte. Cancelled or not, it runs when it counts as begun, and only then.
    #[test]
    fn a_cancel_at_any_moment_never_cuts_a_begun_command_nor_lets_an_ended_one_run() {
        let mut ends = [0, 0];
        for round in 0..60 {
            let stub = Stub::new(r#": >"$DIR/up"; sleep 0.02; printf b; : >"$DIR/ran""#);
            let cancel = AtomicBool::new(false);
            let (end, child) = std::thread::scope(|scope| {
                let running = scope.spawn(|| stub.run(&cancel, LONG));
                within(5.0, || stub.path("up").exists());
                std::thread::sleep(Duration::from_micros(round * 700));
                cancel.store(true, Ordering::SeqCst);
                running.join().unwrap()
            });
            if let Some(mut child) = child {
                child.wait().unwrap();
            }
            let ran = stub.path("ran").exists();
            assert_eq!(ran, end == End::Began, "round {round}: {end:?}");
            ends[usize::from(ran)] += 1;
        }
        assert!(ends[0] > 0 && ends[1] > 0, "one side never came: {ends:?}");
    }

    fn worker(stub: &Stub) -> RunInWorker {
        RunInWorker {
            program: stub.path("stub").into(),
            current: None,
        }
    }

    fn start_until_up(worker: &mut RunInWorker, stub: &Stub) {
        worker.start(vec![0; 8], "-".into(), 3, 42.0);
        stub.pid_in("pid");
    }

    #[test]
    fn it_is_busy_until_the_byte_and_says_once_how_it_ended() {
        let stub = Stub::new(r#"echo $$ >"$DIR/pid"; until [ -e "$DIR/go" ]; do sleep 0.02; done; printf b; sleep 2"#);
        let mut worker = worker(&stub);
        assert!(!worker.busy());
        start_until_up(&mut worker, &stub);
        assert!(worker.busy());
        assert_eq!(worker.take_end(), None);
        std::fs::write(stub.path("go"), "").unwrap();
        let deadline = Instant::now() + Duration::from_secs(5);
        let end = loop {
            if let Some(end) = worker.take_end() {
                break end;
            }
            assert!(Instant::now() < deadline);
            std::thread::sleep(Duration::from_millis(5));
        };
        assert_eq!((end.end, end.generation, end.started_at), (End::Began, 3, 42.0));
        assert!(!worker.busy());
        assert_eq!(worker.take_end(), None);
        // A stop now leaves the command alone.
        worker.finish();
        assert!(!gone(stub.pid_in("pid")));
        assert!(
            within(5.0, || state_of(stub.pid_in("pid")).is_none()),
            "it was not reaped"
        );
    }

    #[test]
    fn a_stop_after_a_bare_wake_word_ended_leaves_nothing_to_start() {
        let stub = Stub::new(r#"echo $$ >"$DIR/pid"; exit 5"#);
        let mut worker = worker(&stub);
        start_until_up(&mut worker, &stub);
        assert!(within(5.0, || gone(stub.pid_in("pid"))));
        std::thread::sleep(Duration::from_millis(300));
        worker.cancel();
        let end = worker.take_end().map(|end| end.end);
        assert_eq!(end, Some(End::Nothing));
    }

    #[test]
    fn a_stop_ends_a_child_that_has_not_begun_and_waits_for_it() {
        let stub = Stub::new(r#"sleep 30 & echo $! >"$DIR/grandchild"; echo $$ >"$DIR/pid"; wait"#);
        let mut worker = worker(&stub);
        start_until_up(&mut worker, &stub);
        worker.finish();
        assert!(gone(stub.pid_in("pid")) && within(1.0, || gone(stub.pid_in("grandchild"))));
        assert!(!worker.busy());
    }

    #[test]
    fn a_program_that_cannot_run_is_the_end_of_it() {
        let mut worker = RunInWorker {
            program: "/nonexistent/never-run".into(),
            current: None,
        };
        worker.start(vec![0; 8], "-".into(), 0, 0.0);
        let deadline = Instant::now() + Duration::from_secs(5);
        while worker.busy() && Instant::now() < deadline {
            if let Some(end) = worker.take_end() {
                assert_eq!(end.end, End::Nothing);
            }
            std::thread::sleep(Duration::from_millis(5));
        }
        assert!(!worker.busy());
    }
}
