//! asking the user: the picker, the confirm card and the hints overlay (`voxcmd ask ...`, were the bash `voxcmd-pick`,
//! `-confirm`, `-hints`), the pending-pick handshake a spoken reply answers them through, and the asker a run uses
//!
//! An ask is a process of its own whose command line says what it is (`voxcmd ask pick ...`): `pending-pick.json` names
//! that process, and a reply, Stop Voice or the bar trust the file only while that process still asks (`read_pending`).
//! Each ask has a private directory under `$XDG_RUNTIME_DIR` holding the answer FIFO; whoever answers writes one line
//! to it, and an empty line is a cancel. The bar publishes any other choices picker in the same file (`Owner::Bar`),
//! with no FIFO: it is answered over the bar's IPC, by a token that changes on every open.
pub mod confirm;
pub mod hints;
pub mod pick;
pub mod reply;

use crate::debug::{self, debug};
use crate::exit::CliError;
use crate::paths;
use crate::process;
use serde::{Deserialize, Deserializer, Serialize};
use std::collections::BTreeMap;
use std::ffi::{CString, OsStr, OsString};
use std::io::{Read, Write};
use std::os::unix::ffi::{OsStrExt, OsStringExt};
use std::os::unix::fs::{FileTypeExt, OpenOptionsExt};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread;
use std::time::{Duration, Instant};

/// The state of the open ask, which a reply reads. Written by `ask`, read by `reply`, `stop` and `util pending-pick`;
/// the field order is the one the suites match on.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PendingPick {
    #[serde(deserialize_with = "number_or_numeric_text")]
    pub pid: u32,
    /// Absent for an ask, which keeps its field order.
    #[serde(default, skip_serializing_if = "Owner::is_ask")]
    pub owner: Owner,
    /// An ask's answer FIFO. The bar has none.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub fifo: Option<PathBuf>,
    /// The bar's token for the open picker, which its answer calls repeat. A reopened picker has a new one.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub token: Option<String>,
    #[serde(default, deserialize_with = "lenient_text")]
    pub label: String,
    /// `confirm` or `hints`; absent for the text picker.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub kind: Option<String>,
    #[serde(default)]
    pub choices: Vec<PickChoice>,
    #[serde(default)]
    pub expansions: BTreeMap<String, Expansion>,
    /// The file holding the expansion key the picker shows, empty for the top level (the text picker only).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub view: Option<PathBuf>,
    /// Present (as a file) while one more listen is left after an unclear reply. Hints write "" when not listening.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub listen_again: Option<String>,
    /// The confirm question's verb, which a reply starting with it answers yes.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub verb: Option<String>,
    /// The bar's own `view`: the expansion key it shows, "" for the top level, rewritten in the file as it changes.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub view_key: Option<String>,
}

/// Who wrote the pending pick and so who takes the answer.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Owner {
    /// A `voxcmd ask` process, answered through its FIFO.
    #[default]
    Ask,
    /// The Quickshell bar, answered with `qs-ipc call picker answer|expand|cancel`.
    Bar,
}

impl Owner {
    fn is_ask(&self) -> bool {
        *self == Self::Ask
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PickChoice {
    #[serde(default, deserialize_with = "lenient_text")]
    pub id: String,
    /// Numbered as shown: "1. Firefox".
    #[serde(default, deserialize_with = "lenient_text")]
    pub label: String,
    /// The expansion Tab opens from this choice.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub expand: Option<String>,
    /// `[left, top, width, height]` on screen, for the hints overlay; kept as the asker gave it.
    #[serde(rename = "box", default, skip_serializing_if = "Option::is_none")]
    pub r#box: Option<serde_json::Value>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Expansion {
    #[serde(default, deserialize_with = "lenient_text")]
    pub title: String,
    #[serde(default)]
    pub choices: Vec<PickChoice>,
}

/// A file someone else wrote: a pid may come as `123` or `"123"`, as the bash `jq -r .pid` read either.
fn number_or_numeric_text<'de, D: Deserializer<'de>>(deserializer: D) -> Result<u32, D::Error> {
    let text = lenient_text(deserializer)?;
    text.parse().map_err(serde::de::Error::custom)
}

/// Text from a scalar of any type, as `jq -r` prints it; null is "".
fn lenient_text<'de, D: Deserializer<'de>>(deserializer: D) -> Result<String, D::Error> {
    Ok(match serde_json::Value::deserialize(deserializer)? {
        serde_json::Value::Null => String::new(),
        serde_json::Value::String(text) => text,
        other => other.to_string(),
    })
}

// ---- the answering side ---------------------------------------------------------------------------------------------

/// The pending pick while its writer still waits: an ask on its FIFO, or the bar that published its open picker. A
/// stale file is left alone: a new ask may be about to replace it.
pub fn read_pending() -> Option<PendingPick> {
    let state: PendingPick = serde_json::from_str(&std::fs::read_to_string(paths::pending_pick()).ok()?).ok()?;
    let live = match state.owner {
        Owner::Ask => state.fifo.as_deref().is_some_and(is_fifo) && still_asking(state.pid),
        Owner::Bar => state.token.as_deref().is_some_and(|token| !token.is_empty()) && is_bar(state.pid),
    };
    live.then_some(state)
}

fn is_fifo(path: &Path) -> bool {
    std::fs::metadata(path).is_ok_and(|meta| meta.file_type().is_fifo())
}

/// `voxcmd util pending-pick`: the pending pick's file text, as the bash `pending_pick` printed it, so a hook can
/// `jq` it. The text is passed through unparsed: the bash checked only that `.pid` and `.fifo` are there, so a state
/// `read_pending` cannot parse (a choice of the wrong type) still prints. Exit 1, silent, when nothing is pending.
pub fn run_pending_pick() -> Result<String, CliError> {
    pending_pick_text(&paths::pending_pick()).ok_or_else(|| CliError::quiet("util pending-pick"))
}

fn pending_pick_text(file: &Path) -> Option<String> {
    let text = std::fs::read_to_string(file).ok()?;
    let state: serde_json::Value = serde_json::from_str(&text).ok()?;
    // Numeric text is a pid too, as the bash used whatever `.pid` held in the /proc path.
    let pid = match state.get("pid")? {
        serde_json::Value::Number(number) => number.to_string(),
        serde_json::Value::String(text) => text.clone(),
        _ => return None,
    };
    let live = match state.get("owner").map(serde_json::Value::as_str) {
        None => {
            let fifo = state.get("fifo")?.as_str()?;
            is_fifo(Path::new(fifo)) && pid.parse().is_ok_and(still_asking)
        }
        Some(Some("bar")) => {
            let token = state.get("token")?.as_str()?;
            !token.is_empty() && pid.parse().is_ok_and(is_bar)
        }
        Some(_) => false,
    };
    // The bash printed through `$(...)`, which drops trailing newlines; main adds the one.
    live.then(|| text.trim_end_matches('\n').to_string())
}

/// Whether the pick read earlier is still the one waiting: Stop Voice may have cancelled it since, or the bar reopened
/// its picker (a new token).
pub fn still_pending(earlier: &PendingPick) -> bool {
    read_pending().is_some_and(|now| same_question(&now, earlier))
}

fn same_question(now: &PendingPick, earlier: &PendingPick) -> bool {
    PickId::of(now) == PickId::of(earlier)
}

/// What tells one open pick from the next: the fields `same_question` compares. A voice reply pins it when its
/// recording starts, so a picker opened during the transcription is not answered. Passed to the watcher as JSON.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PickId {
    pid: u32,
    owner: Owner,
    fifo: Option<PathBuf>,
    token: Option<String>,
}

impl PickId {
    pub fn of(pick: &PendingPick) -> Self {
        Self {
            pid: pick.pid,
            owner: pick.owner,
            fifo: pick.fifo.clone(),
            token: pick.token.clone(),
        }
    }

    pub fn encode(&self) -> String {
        serde_json::to_string(self).unwrap_or_default()
    }

    /// None for text that is not an encoded id, which leaves the reply unpinned.
    pub fn parse(text: &str) -> Option<Self> {
        serde_json::from_str(text).ok()
    }

    /// Stands for a pin that could not be read: no live pick has pid 0, so a reply holding it answers nothing.
    pub fn unreadable() -> Self {
        Self {
            pid: 0,
            owner: Owner::Ask,
            fifo: None,
            token: None,
        }
    }

    pub fn matches(&self, pick: &PendingPick) -> bool {
        *self == Self::of(pick)
    }
}

const ASK_KINDS: [&str; 3] = ["pick", "confirm", "hints"];

/// The pid in the file still asks: it runs as `voxcmd[-rs] ask <kind>`. A pid since reused by another process fails.
fn still_asking(pid: u32) -> bool {
    std::fs::read(format!("/proc/{pid}/cmdline")).is_ok_and(|cmdline| is_asker_command_line(&cmdline))
}

/// The pid in the file is still a Quickshell bar. A bar that reloaded keeps its pid, which the token tells apart.
fn is_bar(pid: u32) -> bool {
    std::fs::read(format!("/proc/{pid}/cmdline")).is_ok_and(|cmdline| is_bar_command_line(&cmdline))
}

const BAR_POLL: Duration = Duration::from_secs(1);

/// The running bar's pid, found as `hypr/.config/hypr/scripts/qs-ipc` finds it: keep the rule in step with that script and
/// with `bar_pid` in `.claude/skills/owner-test-bar/owner-test-bar.sh`. Throwaway instances (`-p` under /tmp, under the
/// agent folder or under TMPDIR) are not the bar. A pid that dies and is reused by another `qs` reads as alive: an
/// accepted limit, the wait then ends at its timeout as before.
fn bar_pid() -> Option<u32> {
    let output = Command::new("pgrep")
        .args(["-af", r"^([^ ]*/)?(qs|quickshell) (.* )?(-n|--no-duplicate)( |$)"])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .ok()?;
    let dirs = throwaway_dirs(
        std::env::var("TMPDIR").ok().as_deref(),
        std::env::var("XDG_CACHE_HOME").ok().as_deref(),
        std::env::var("HOME").ok().as_deref(),
    );
    last_non_throwaway_pid(&String::from_utf8_lossy(&output.stdout), &dirs)
}

/// The folders whose `qs -p` instances are throwaways: /tmp, the agent folder that `agent-run` gives agents as TMPDIR
/// (`$XDG_CACHE_HOME/agent-tmp`, else `$HOME/.cache/agent-tmp`, absolute paths only) and a TMPDIR set to another folder.
fn throwaway_dirs(tmpdir: Option<&str>, xdg_cache_home: Option<&str>, home: Option<&str>) -> Vec<String> {
    let mut dirs = vec!["/tmp".to_string()];
    let cache = match (
        xdg_cache_home.filter(|dir| !dir.is_empty()),
        home.filter(|dir| !dir.is_empty()),
    ) {
        (Some(dir), _) => Some(dir.to_string()),
        (None, Some(dir)) => Some(format!("{}/.cache", dir.trim_end_matches('/'))),
        (None, None) => None,
    };
    if let Some(cache) = cache.filter(|dir| dir.starts_with('/')) {
        dirs.push(format!("{}/agent-tmp", cache.trim_end_matches('/')));
    }
    // A TMPDIR of only slashes would match every absolute path, so it adds nothing.
    if let Some(dir) = tmpdir
        .map(|dir| dir.trim_end_matches('/'))
        .filter(|dir| !dir.is_empty())
    {
        dirs.push(dir.to_string());
    }
    dirs
}

/// The pid at the start of the last `pgrep -af` line that is not a throwaway instance (`-p <dir>/...` for a dir in
/// `throwaway_dirs`). The folder names are matched as plain text.
fn last_non_throwaway_pid(pgrep_lines: &str, throwaway_dirs: &[String]) -> Option<u32> {
    let markers: Vec<String> = throwaway_dirs.iter().map(|dir| format!(" -p {dir}/")).collect();
    pgrep_lines
        .lines()
        .rfind(|line| !markers.iter().any(|marker| line.contains(marker)))?
        .split(' ')
        .next()?
        .parse()
        .ok()
}

/// `qs` or `quickshell` from any path, as `qs-ipc` finds the bar.
fn is_bar_command_line(cmdline: &[u8]) -> bool {
    let program = cmdline.split(|&byte| byte == 0).next().unwrap_or_default();
    let name = program.rsplit(|&byte| byte == b'/').next().unwrap_or_default();
    name == b"qs" || name == b"quickshell"
}

fn is_asker_command_line(cmdline: &[u8]) -> bool {
    let text = String::from_utf8_lossy(cmdline);
    let args: Vec<&str> = text.split('\0').collect();
    let program = args[0].rsplit('/').next().unwrap_or_default();
    matches!(program, "voxcmd" | "voxcmd-rs")
        && args.get(1) == Some(&"ask")
        && args.get(2).is_some_and(|kind| ASK_KINDS.contains(kind))
}

/// Writes one answer line to an asker's FIFO; empty is a cancel, as Esc is. Gives up after 2 seconds without a reader:
/// the asker may have exited between reading its state and this write.
pub fn write_answer(fifo: &Path, answer: &str) -> bool {
    let deadline = Instant::now() + Duration::from_secs(2);
    let mut fifo_file = loop {
        // Non-blocking, so a FIFO nobody reads fails (ENXIO) instead of blocking the open.
        match std::fs::OpenOptions::new()
            .write(true)
            .custom_flags(libc::O_NONBLOCK)
            .open(fifo)
        {
            Ok(file) => break file,
            Err(error) if error.raw_os_error() == Some(libc::ENXIO) && Instant::now() < deadline => {
                thread::sleep(Duration::from_millis(10));
            }
            Err(_) => return false,
        }
    };
    set_blocking(&fifo_file);
    fifo_file.write_all(format!("{answer}\n").as_bytes()).is_ok()
}

fn set_blocking(file: &std::fs::File) {
    use std::os::fd::AsRawFd;
    let fd = file.as_raw_fd();
    // SAFETY: fcntl on a descriptor the caller owns.
    unsafe {
        let flags = libc::fcntl(fd, libc::F_GETFL);
        if flags >= 0 {
            libc::fcntl(fd, libc::F_SETFL, flags & !libc::O_NONBLOCK);
        }
    }
}

/// For an ask answered by key, click or timeout while its reply recording still runs: the watcher whose pid the owner
/// file holds is told to drop that recording (its discard flag), which it does on its next poll. Only the watcher can
/// tell its recording from a dictation started since: voxtype has no recording ids. A no-op once the watcher is gone.
pub fn cancel_owned_recording(owner_file: &Path) {
    let Ok(text) = std::fs::read_to_string(owner_file) else {
        return;
    };
    let Ok(watcher) = text.trim_end_matches('\n').parse::<libc::pid_t>() else {
        return;
    };
    // SAFETY: signal 0 only checks that the process exists.
    if unsafe { libc::kill(watcher, 0) } != 0 {
        return;
    }
    debug(&format!(
        "answered without voice: discarding watcher {watcher}'s recording"
    ));
    let _ = std::fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(paths::runtime_dir().join(format!("discard.{watcher}")));
}

/// `voxcmd internal cancel-owned-recording <owner file>`.
pub fn run_cancel_owned_recording(args: &[String]) -> Result<(), CliError> {
    let owner_file = args
        .first()
        .ok_or_else(|| CliError::usage("internal cancel-owned-recording", "usage: <recording owner file>"))?;
    cancel_owned_recording(Path::new(owner_file));
    Ok(())
}

/// Starts a reply's recording as `voxcmd listen --start-only` does: only from idle, never stopping a recording someone
/// else started. With an owner file, the watcher keeps its pid there while voxtype records or transcribes, so the ask
/// can cancel only its own recording.
pub fn listen_start_only(owner_file: Option<&Path>) -> bool {
    crate::voice::listen::start_only(owner_file)
}

/// `listen_start_only` for a reply to `pick`, the pick the caller saw open.
pub fn listen_start_only_for(pick: PendingPick) -> bool {
    crate::voice::listen::start_only_for(pick)
}

// ---- the asking side ------------------------------------------------------------------------------------------------

/// INT, TERM or HUP arrived. The ask then cleans up and exits 1.
#[derive(Debug)]
pub struct Stopped;

/// INT, TERM and HUP while asking only mark the ask stopped, so it cleans up before it exits, as the bash helpers'
/// traps did: the mark is noticed between steps, never in the middle of one (a call to the bar runs to its end first).
/// A handler, not a blocked mask: children would inherit the mask, but exec resets a handler to the default.
pub struct StopSignals;

static STOP_RECEIVED: AtomicBool = AtomicBool::new(false);

extern "C" fn mark_stopped(_signal: libc::c_int) {
    STOP_RECEIVED.store(true, Ordering::SeqCst);
}

impl StopSignals {
    /// Also unblocks the three, which a parent's blocked mask would otherwise keep from ever arriving; one already
    /// pending is then marked at once.
    pub fn hold() -> Self {
        // SAFETY: a zeroed sigset filled by sigemptyset and sigaddset.
        let mut stop_set: libc::sigset_t = unsafe { std::mem::zeroed() };
        for signal in [libc::SIGINT, libc::SIGTERM, libc::SIGHUP] {
            // SAFETY: the handler only stores to an atomic; SA_RESTART resumes the call it interrupted.
            unsafe {
                let mut action: libc::sigaction = std::mem::zeroed();
                action.sa_sigaction = mark_stopped as extern "C" fn(libc::c_int) as libc::sighandler_t;
                action.sa_flags = libc::SA_RESTART;
                libc::sigemptyset(&mut action.sa_mask);
                libc::sigaction(signal, &action, std::ptr::null_mut());
                libc::sigaddset(&mut stop_set, signal);
            }
        }
        // SAFETY: changes only this thread's mask, the one the ask runs on.
        unsafe { libc::pthread_sigmask(libc::SIG_UNBLOCK, &stop_set, std::ptr::null_mut()) };
        Self
    }

    pub fn check(&self) -> Result<(), Stopped> {
        if STOP_RECEIVED.load(Ordering::SeqCst) {
            Err(Stopped)
        } else {
            Ok(())
        }
    }
}

/// An ask's private directory, `$XDG_RUNTIME_DIR/voxcmd-<kind>.XXXXXX` (a suite matches the prefix), holding the
/// answer FIFO `result` and the recording owner file. Cleaned up when dropped.
pub struct Asking {
    pub dir: PathBuf,
    pub fifo: PathBuf,
    owner_file: PathBuf,
    cleaned: bool,
    /// The bar showing the question, whose death ends the wait. None: not watched, so the wait runs to its timeout.
    bar_pid: Option<u32>,
}

impl Asking {
    pub fn create(kind: &str) -> Result<Self, CliError> {
        let failed = |what: &str| {
            CliError::failed(
                &format!("ask {kind}"),
                format!("{what}: {}", std::io::Error::last_os_error()),
            )
        };
        let template = paths::user_runtime_dir().join(format!("voxcmd-{kind}.XXXXXX"));
        let mut template = CString::new(template.into_os_string().into_vec())
            .map_err(|_| failed("bad runtime dir"))?
            .into_bytes_with_nul();
        // SAFETY: mkdtemp rewrites the X's of the NUL-terminated buffer it is given.
        if unsafe { libc::mkdtemp(template.as_mut_ptr().cast()) }.is_null() {
            return Err(failed("cannot make the ask's directory"));
        }
        template.pop();
        let dir = PathBuf::from(OsString::from_vec(template));
        let asking = Self {
            fifo: dir.join("result"),
            owner_file: dir.join("recording-owner"),
            dir,
            cleaned: false,
            bar_pid: None,
        };
        let fifo = CString::new(asking.fifo.as_os_str().as_bytes()).map_err(|_| failed("bad runtime dir"))?;
        // SAFETY: mkfifo on a NUL-terminated path.
        if unsafe { libc::mkfifo(fifo.as_ptr(), 0o600) } != 0 {
            return Err(failed("cannot make the answer FIFO"));
        }
        Ok(asking)
    }

    /// Starts watching the running bar. Call it only once the bar has taken the question: a question shown by rofi
    /// outlives the bar, and a bar that restarted first is not the one showing it.
    pub fn watch_bar(&mut self) {
        self.bar_pid = bar_pid();
    }

    /// Replaces `pending-pick.json` in one step, before the question shows, so a reply recording started now or by
    /// the voice key goes to this ask.
    pub fn publish(&self, pending: &PendingPick) -> Result<(), CliError> {
        let failed = |error: std::io::Error| CliError::failed("ask", format!("cannot write the pending pick: {error}"));
        let staged = self.dir.join("pending-pick.json");
        let json = serde_json::to_string(pending).expect("the pending pick serializes");
        std::fs::write(&staged, json + "\n").map_err(failed)?;
        std::fs::create_dir_all(paths::runtime_dir()).map_err(failed)?;
        std::fs::rename(&staged, paths::pending_pick()).map_err(failed)
    }

    /// `--listen`: starts the reply recording before the question shows, so the microphone is live when it appears (an
    /// answer said the moment it shows is otherwise half lost), and waits up to 2 seconds for voxtype to report it.
    /// None when voxtype was busy, else how long it waited, in milliseconds.
    pub fn start_reply_recording(&self, signals: &StopSignals) -> Result<Option<u32>, Stopped> {
        let started = listen_start_only(Some(&self.owner_file));
        signals.check()?;
        if !started {
            return Ok(None);
        }
        let mut polls = 0;
        while polls < 40 && !self.reply_recording_live() {
            thread::sleep(Duration::from_millis(50));
            signals.check()?;
            polls += 1;
        }
        Ok(Some(polls * 50))
    }

    fn reply_recording_live(&self) -> bool {
        let recording = std::fs::read_to_string(paths::voxtype_state())
            .is_ok_and(|state| state.trim_end_matches('\n') == "recording");
        recording && std::fs::metadata(&self.owner_file).is_ok_and(|meta| meta.len() > 0)
    }

    /// The first line written to the FIFO (not EOF: rofi keeps it open while a voice reply arrives through it), or ""
    /// once `timeout` passes (read as `timeout(1)` reads it: "0.2", "5m"; 0 is none) or every writer closed it. Read
    /// by `timeout <t> head -n 1`, as the bash helpers read it, so a suite still finds the reader it waits for.
    pub fn read_answer(&self, timeout: &str, signals: &StopSignals) -> Result<String, Stopped> {
        let mut command = Command::new("timeout");
        command
            .arg(timeout)
            .args(["head", "-n", "1"])
            .arg(&self.fifo)
            .stdin(Stdio::null())
            .stdout(Stdio::piped());
        // `timeout` moves to a process group of its own, which a stop signal to the ask's group misses. It is TERMed
        // when the ask dies, even when the ask is killed outright, and passes that on to `head`.
        process::die_with_parent(&mut command);
        let Ok(mut reader) = command.spawn() else {
            return Ok(String::new());
        };
        let mut stdout = reader.stdout.take().expect("piped");
        let collected = thread::spawn(move || {
            let mut answer = String::new();
            let _ = stdout.read_to_string(&mut answer);
            answer
        });
        // A bar that died takes its picker with it and nobody writes the FIFO, so the wait ends as a cancel.
        let mut last_poll = Instant::now();
        let bar_gone = || {
            if last_poll.elapsed() < BAR_POLL {
                return false;
            }
            last_poll = Instant::now();
            self.bar_pid.is_some_and(|pid| !is_bar(pid))
        };
        wait_unless(&mut reader, signals, bar_gone)?;
        let answer = collected.join().unwrap_or_default();
        Ok(answer.trim_end_matches('\n').to_string())
    }

    /// Whether the pending pick is this ask's.
    pub fn owns_pending_pick(&self) -> bool {
        std::fs::read_to_string(paths::pending_pick())
            .ok()
            .and_then(|text| serde_json::from_str::<serde_json::Value>(&text).ok())
            .is_some_and(|state| state["pid"].as_u64() == Some(u64::from(std::process::id())))
    }

    /// Removes the pending pick if it is still this ask's (a newer one may have replaced it), drops the reply recording
    /// when nobody answered by voice, and removes the directory. Runs once.
    pub fn clean_up(&mut self) {
        if std::mem::replace(&mut self.cleaned, true) {
            return;
        }
        if self.owns_pending_pick() {
            let _ = std::fs::remove_file(paths::pending_pick());
        }
        if self.owner_file.exists() {
            cancel_owned_recording(&self.owner_file);
        }
        let _ = std::fs::remove_dir_all(&self.dir);
    }
}

impl Drop for Asking {
    fn drop(&mut self) {
        self.clean_up();
    }
}

/// An ask's timeout setting as `timeout(1)` reads it, with empty counting as unset as `${VAR:-default}` does.
pub fn timeout_setting(name: &str, default: &str) -> String {
    std::env::var(name)
        .ok()
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| default.to_string())
}

/// Waits for a child, sending it TERM and returning `Stopped` when a held signal arrives first. TERM rather than KILL:
/// `timeout` passes it on to the `head` blocked opening the FIFO, which would otherwise outlive it.
pub fn wait_or_terminate(child: &mut Child, signals: &StopSignals) -> Result<std::process::ExitStatus, Stopped> {
    wait_unless(child, signals, || false)
}

/// `wait_or_terminate`, also sending TERM and returning the status the child ends with when `give_up` turns true.
fn wait_unless(
    child: &mut Child,
    signals: &StopSignals,
    mut give_up: impl FnMut() -> bool,
) -> Result<std::process::ExitStatus, Stopped> {
    loop {
        match child.try_wait() {
            Ok(Some(status)) => return Ok(status),
            Ok(None) => {}
            Err(_) => return Err(Stopped),
        }
        let stopped = signals.check().is_err();
        if stopped || give_up() {
            if let Ok(pid) = libc::pid_t::try_from(child.id()) {
                // SAFETY: kill only sends a signal.
                unsafe { libc::kill(pid, libc::SIGTERM) };
            }
            let status = child.wait();
            return match status {
                Ok(status) if !stopped => Ok(status),
                _ => Err(Stopped),
            };
        }
        thread::sleep(Duration::from_millis(10));
    }
}

/// Ends a picker still running and what it started (rofi under `sh -c`), as `pkill -P <pid>; kill <pid>` did.
pub fn terminate_with_children(picker: &Child) {
    let _ = Command::new("pkill")
        .args(["-P", &picker.id().to_string()])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
    if let Ok(pid) = libc::pid_t::try_from(picker.id()) {
        // SAFETY: kill only sends a signal.
        unsafe { libc::kill(pid, libc::SIGTERM) };
    }
}

/// `[ -x <path> ]`.
pub fn is_executable(path: &Path) -> bool {
    // SAFETY: access on a NUL-terminated path.
    CString::new(path.as_os_str().as_bytes()).is_ok_and(|path| unsafe { libc::access(path.as_ptr(), libc::X_OK) } == 0)
}

/// What `qs-ipc call <args>` printed, without trailing newlines; "" when it could not start. Unbounded, as the bash
/// helpers' calls were.
pub fn qs_ipc_call(args: &[&OsStr]) -> String {
    let output = Command::new(paths::qs_ipc())
        .arg("call")
        .args(args)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output();
    output.map_or_else(
        |_| String::new(),
        |output| {
            String::from_utf8_lossy(&output.stdout)
                .trim_end_matches('\n')
                .to_string()
        },
    )
}

/// One word quoted for `sh -c`: the rofi fallbacks are command strings that the bar's `qs-picker` runs.
pub fn shell_quote(word: &OsStr) -> String {
    format!("'{}'", word.to_string_lossy().replace('\'', r"'\''"))
}

// ---- asking from a run ----------------------------------------------------------------------------------------------

/// Who shows the choices.
pub enum PickWith<'a> {
    /// The text picker.
    Picker,
    /// An integration's own picker (click's numbered boxes), by the command the integration names.
    Command(&'a str),
}

pub trait Asker: Sync {
    /// Whether the user said yes. `verb` is the question's first word, which a spoken answer starting with it confirms.
    /// `listen` records the answer by voice too.
    fn confirm(&self, question: &str, verb: &str, listen: bool) -> bool;
    /// The index of the choice picked, none when the picker was cancelled. `choices` is the JSON `[{id, label}]`.
    fn pick(&self, with: &PickWith, label: &str, choices: &str, listen: bool) -> Option<usize>;
}

/// Asks through `voxcmd ask <kind>` in a process of its own, whose command line is what makes its pending pick
/// answerable; or through `$VOXCMD_ASK_CMD <kind> ...` when that is set, the seam the suites stub asking through.
pub struct AskWith {
    program: PathBuf,
    leading_args: Vec<OsString>,
}

impl AskWith {
    pub fn from_env() -> Self {
        match std::env::var_os("VOXCMD_ASK_CMD").filter(|cmd| !cmd.is_empty()) {
            Some(ask_cmd) => Self::new(ask_cmd.into(), Vec::new()),
            None => Self::new(this_binary(), vec!["ask".into()]),
        }
    }

    pub fn new(program: PathBuf, leading_args: Vec<OsString>) -> Self {
        Self { program, leading_args }
    }

    /// The command that asks a question of this kind; its arguments follow.
    pub fn command(&self, kind: &str) -> Command {
        let mut command = Command::new(&self.program);
        command.args(&self.leading_args).arg(kind);
        if debug::withheld() {
            command.env(debug::WITHHELD_ENV, "1");
        }
        command
    }

    /// The id the text picker answers for choices that carry their own ids, none when it was cancelled or answered with nothing. `expansions` is
    /// what Tab opens on a choice: `{key: {title, choices}}`.
    pub fn pick_id(&self, label: &str, choices: &str, expansions: &str) -> Option<String> {
        let mut command = self.command("pick");
        command.args([label, choices, expansions]);
        let answer = Self::run(command)?;
        let answer = answer.trim_end_matches('\n');
        // An empty answer is a cancel; the bash routed the empty phrase instead.
        (!answer.is_empty()).then(|| answer.to_string())
    }

    /// Runs an asker to its end, its group listed so that Stop Voice reaches it; stderr is passed on.
    fn run(mut command: Command) -> Option<String> {
        let outcome = match process::run_ask_to_end(&mut command) {
            Ok(outcome) => outcome,
            Err(error) => {
                debug(&format!(
                    "cannot run the asker {}: {error}",
                    command.get_program().to_string_lossy()
                ));
                return None;
            }
        };
        eprint!("{}", outcome.stderr);
        (outcome.code() == Some(0)).then_some(outcome.stdout)
    }
}

/// This binary's path. Once a rebuild has replaced the running binary, Linux names it `<path> (deleted)`; the path
/// then holds the new build, which asks as well.
pub fn this_binary() -> PathBuf {
    std::env::current_exe().map_or_else(|_| "voxcmd".into(), without_deleted_mark)
}

fn without_deleted_mark(exe: PathBuf) -> PathBuf {
    match exe.as_os_str().as_bytes().strip_suffix(b" (deleted)") {
        Some(rebuilt) if !exe.exists() => PathBuf::from(OsStr::from_bytes(rebuilt)),
        _ => exe,
    }
}

/// click.sh's `pick_command=voxcmd-hints` (a path beside voxcmd by now) is this binary's `ask hints`.
fn names_hints(command: &str) -> bool {
    Path::new(command)
        .file_name()
        .is_some_and(|name| name == "voxcmd-hints")
}

impl Asker for AskWith {
    fn confirm(&self, question: &str, verb: &str, listen: bool) -> bool {
        let mut command = self.command("confirm");
        command.args(["--verb", verb]);
        if listen {
            command.arg("--listen");
        }
        command.arg(question);
        Self::run(command).is_some()
    }

    fn pick(&self, with: &PickWith, label: &str, choices: &str, listen: bool) -> Option<usize> {
        let mut command = match with {
            PickWith::Picker => self.command("pick"),
            PickWith::Command(path) if names_hints(path) => self.command("hints"),
            PickWith::Command(path) => Command::new(path),
        };
        if listen {
            command.arg("--listen");
        }
        command.args([label, choices]);
        Self::run(command)?.trim().parse().ok()
    }
}

/// Replaces this process with another asker, as the bash `exec` did: stdout, the exit status and signals are then that
/// process's. Returns only when it could not start.
pub fn exec(mut command: Command) -> CliError {
    let error = command.exec();
    CliError::failed("ask", format!("cannot run the text picker: {error}"))
}

// The integration tests' stub writer, shared by path since src/ cannot see tests/ as a module.
#[cfg(test)]
#[path = "../../tests/executable/mod.rs"]
pub(crate) mod executable;

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    #[test]
    fn the_bar_is_the_last_running_instance_that_is_not_a_throwaway() {
        let tmp = vec!["/tmp".to_string()];
        let lines =
            "11 /usr/bin/qs -n\n22 /usr/bin/qs -n -p /tmp/render\n33 qs --no-duplicate\n44 qs -n -p /tmp/x/shell.qml";
        assert_eq!(last_non_throwaway_pid(lines, &tmp), Some(33));
        assert_eq!(last_non_throwaway_pid("22 qs -n -p /tmp/render", &tmp), None);
        assert_eq!(last_non_throwaway_pid("", &tmp), None);
    }

    #[test]
    fn throwaways_sit_in_tmp_the_agent_folder_and_tmpdir() {
        let bar = "100 /usr/bin/qs -n\n";
        // The owner's call has no TMPDIR: the agent folder tells its throwaway apart.
        let owner = throwaway_dirs(None, None, Some("/home/tester"));
        assert_eq!(owner, ["/tmp", "/home/tester/.cache/agent-tmp"]);
        let in_agent_folder = format!("{bar}200 qs -n -p /home/tester/.cache/agent-tmp/r/shell.qml");
        assert_eq!(last_non_throwaway_pid(&in_agent_folder, &owner), Some(100));
        // An agent's call has TMPDIR in the agent folder: a throwaway in /tmp is still none.
        let agent = throwaway_dirs(Some("/home/tester/.cache/agent-tmp"), None, Some("/home/tester"));
        let in_tmp = format!("{bar}200 qs -n -p /tmp/r/shell.qml");
        assert_eq!(last_non_throwaway_pid(&in_tmp, &agent), Some(100));
        // XDG_CACHE_HOME moves the agent folder, another TMPDIR adds its own, a relative home adds nothing.
        let moved = throwaway_dirs(Some("/elsewhere/"), Some("/home/xdg"), Some("/home/tester"));
        assert_eq!(moved, ["/tmp", "/home/xdg/agent-tmp", "/elsewhere"]);
        assert_eq!(throwaway_dirs(None, None, Some("rel")), ["/tmp"]);
        assert_eq!(throwaway_dirs(None, Some(""), None), ["/tmp"]);
        assert_eq!(throwaway_dirs(Some("//"), None, None), ["/tmp"]);
        assert_eq!(throwaway_dirs(Some("/x//"), None, None), ["/tmp", "/x"]);
        // The real bar is found as the newest instance, and a dot in a folder name is no wildcard.
        let newest = "200 qs -n -p /tmp/r/shell.qml\n300 qs -n -p /home/tester/.config/quickshell/shell.qml";
        assert_eq!(last_non_throwaway_pid(newest, &owner), Some(300));
        let dotted = throwaway_dirs(Some("/a.b"), None, None);
        assert_eq!(
            last_non_throwaway_pid("100 qs -n -p /a.b/r/s.qml\n300 qs -n -p /aXb/r/s.qml", &dotted),
            Some(300)
        );
    }
    use std::io::{BufRead, BufReader};

    pub(crate) fn script(dir: &std::path::Path, name: &str, body: &str) -> PathBuf {
        let path = dir.join(name);
        executable::write_executable(&path, &format!("#!/bin/sh\n{body}\n"));
        path
    }

    #[test]
    fn the_seam_command_gets_the_kind_then_the_arguments() {
        let dir = tempfile::tempdir().unwrap();
        let log = dir.path().join("calls");
        let stub = script(
            dir.path(),
            "stub",
            &format!(
                "printf '%s|' \"$@\" >> '{}'; echo >> '{0}'; [ \"$1\" = confirm ] || echo 1",
                log.display()
            ),
        );
        let ask = AskWith::new(stub, Vec::new());
        assert!(ask.confirm("Close it?", "close", false));
        assert!(ask.confirm("Close it?", "close", true));
        assert_eq!(
            ask.pick(&PickWith::Picker, "Which command?", "[{\"id\":\"0\"}]", false),
            Some(1)
        );
        assert_eq!(
            ask.pick(
                &PickWith::Command("/pkg/.local/bin/voxcmd-hints"),
                "Which one?",
                "[]",
                true
            ),
            Some(1)
        );
        assert_eq!(
            std::fs::read_to_string(&log).unwrap(),
            "confirm|--verb|close|Close it?|\nconfirm|--verb|close|--listen|Close it?|\n\
             pick|Which command?|[{\"id\":\"0\"}]|\nhints|--listen|Which one?|[]|\n"
        );
    }

    #[test]
    fn an_integrations_own_pick_command_runs_as_named() {
        let dir = tempfile::tempdir().unwrap();
        let log = dir.path().join("calls");
        let own = script(
            dir.path(),
            "fake-pick",
            &format!("echo \"$*\" > '{}'; echo 2", log.display()),
        );
        let ask = AskWith::new(PathBuf::from("/nonexistent"), Vec::new());
        assert_eq!(
            ask.pick(&PickWith::Command(own.to_str().unwrap()), "Which one?", "[]", false),
            Some(2)
        );
        assert_eq!(std::fs::read_to_string(&log).unwrap(), "Which one? []\n");
    }

    #[test]
    fn a_cancelled_or_unreadable_pick_is_none() {
        let dir = tempfile::tempdir().unwrap();
        let cancel = script(dir.path(), "cancel", "exit 1");
        let junk = script(dir.path(), "junk", "echo banana");
        assert_eq!(
            AskWith::new(cancel, Vec::new()).pick(&PickWith::Picker, "l", "[]", false),
            None
        );
        assert_eq!(
            AskWith::new(junk, Vec::new()).pick(&PickWith::Picker, "l", "[]", false),
            None
        );
    }

    #[test]
    fn a_rebuilt_binary_is_asked_by_its_path() {
        let dir = tempfile::tempdir().unwrap();
        let rebuilt = dir.path().join("voxcmd");
        let deleted = dir.path().join("voxcmd (deleted)");
        assert_eq!(without_deleted_mark(deleted.clone()), rebuilt);
        std::fs::write(&deleted, "").unwrap();
        assert_eq!(without_deleted_mark(deleted.clone()), deleted);
        assert_eq!(without_deleted_mark(rebuilt.clone()), rebuilt);
    }

    #[test]
    fn an_asker_is_voxcmd_ask() {
        let asking: [&[u8]; 3] = [
            b"/home/u/target/release/voxcmd\0ask\0pick\0Which?\0[]\0",
            b"voxcmd-rs\0ask\0hints\0--listen\0Which?\0[]\0",
            b"/usr/bin/voxcmd\0ask\0confirm\0",
        ];
        let other: [&[u8]; 7] = [
            b"/bin/bash\0/home/u/.local/bin/voxcmd-confirm\0--verb\0close\0Close it?\0",
            b"/tmp/x/voxcmd-hints\x0060\0",
            b"/home/u/target/release/voxcmd\0run\0close firefox\0",
            b"/usr/bin/voxcmd\0ask\0",
            b"/usr/bin/voxcmd\0ask\0other\0",
            b"/usr/bin/myvoxcmd\0ask\0pick\0",
            b"sleep\x0060\0",
        ];
        for cmdline in asking {
            assert!(is_asker_command_line(cmdline), "{}", String::from_utf8_lossy(cmdline));
        }
        for cmdline in other {
            assert!(!is_asker_command_line(cmdline), "{}", String::from_utf8_lossy(cmdline));
        }
    }

    #[test]
    fn a_pending_pick_reads_as_the_bash_helpers_wrote_it() {
        let written = r#"{"pid":"42","fifo":"/r/voxcmd-hints.x/result","label":"Which one?","kind":"hints",
            "choices":[{"id":7,"label":"1. Next","box":[1,2,3,4]}],"expansions":{},"listen_again":""}"#;
        let state: PendingPick = serde_json::from_str(written).unwrap();
        assert_eq!(state.pid, 42);
        assert_eq!(state.choices[0].id, "7");
        assert_eq!(state.choices[0].r#box, Some(serde_json::json!([1, 2, 3, 4])));
        assert_eq!(state.listen_again.as_deref(), Some(""));
        assert!(serde_json::from_str::<PendingPick>(r#"{"pid":"x","fifo":"/f"}"#).is_err());
    }

    #[test]
    fn the_pending_pick_keeps_the_helpers_field_order() {
        let state = PendingPick {
            pid: 1,
            owner: Owner::Ask,
            fifo: Some("/f".into()),
            token: None,
            label: "Which one?".into(),
            kind: Some("hints".into()),
            choices: Vec::new(),
            expansions: BTreeMap::new(),
            view: None,
            listen_again: Some(String::new()),
            verb: None,
            view_key: None,
        };
        assert_eq!(
            serde_json::to_string(&state).unwrap(),
            r#"{"pid":1,"fifo":"/f","label":"Which one?","kind":"hints","choices":[],"expansions":{},"listen_again":""}"#
        );
    }

    #[test]
    fn a_bar_entry_reads_without_a_fifo_and_an_unknown_owner_does_not() {
        let written = r#"{"pid":7,"owner":"bar","token":"k1","label":"Session","choices":[{"id":"Work","label":"Work",
            "expand":"w"}],"expansions":{"w":{"title":"Work apps","choices":[{"id":"Mail","label":"Mail"}]}},"view_key":"w"}"#;
        let state: PendingPick = serde_json::from_str(written).unwrap();
        assert_eq!((state.owner, state.fifo.as_ref()), (Owner::Bar, None));
        assert_eq!(state.token.as_deref(), Some("k1"));
        assert_eq!(state.view_key.as_deref(), Some("w"));
        assert_eq!(state.expansions["w"].choices[0].label, "Mail");
        assert!(serde_json::from_str::<PendingPick>(r#"{"pid":7,"owner":"rofi"}"#).is_err());
    }

    #[test]
    fn the_bar_is_qs_or_quickshell_from_any_path() {
        for cmdline in [&b"qs\0-n\0"[..], b"/usr/bin/quickshell\0-n\0-p\0/x\0", b"qs\0"] {
            assert!(is_bar_command_line(cmdline), "{}", String::from_utf8_lossy(cmdline));
        }
        for cmdline in [&b"sleep\x0060\0"[..], b"/usr/bin/qsx\0", b"/home/u/qs/sleep\0", b""] {
            assert!(!is_bar_command_line(cmdline), "{}", String::from_utf8_lossy(cmdline));
        }
    }

    #[test]
    fn a_reopened_bar_picker_is_a_new_question() {
        let bar = |pid, token: &str| PendingPick {
            pid,
            owner: Owner::Bar,
            fifo: None,
            token: Some(token.to_string()),
            label: String::new(),
            kind: None,
            choices: Vec::new(),
            expansions: BTreeMap::new(),
            view: None,
            listen_again: None,
            verb: None,
            view_key: Some(String::new()),
        };
        let earlier = bar(7, "k1");
        let mut shown_deeper = bar(7, "k1");
        shown_deeper.view_key = Some("w".to_string());
        assert!(
            same_question(&shown_deeper, &earlier),
            "a Tab into a list is the same question"
        );
        assert!(!same_question(&bar(7, "k2"), &earlier), "reloaded or reopened");
        assert!(!same_question(&bar(8, "k1"), &earlier), "another bar");
    }

    #[test]
    fn an_answer_reaches_a_reader_and_a_fifo_nobody_reads_gives_up() {
        let dir = tempfile::tempdir().unwrap();
        let make_fifo = |name: &str| {
            let fifo = dir.path().join(name);
            let path = CString::new(fifo.as_os_str().as_bytes()).unwrap();
            // SAFETY: mkfifo on a NUL-terminated path.
            assert_eq!(unsafe { libc::mkfifo(path.as_ptr(), 0o600) }, 0);
            fifo
        };
        // A parallel test spawning a child copies every open descriptor, these FIFO ends included, into it until its
        // exec closes them. So the read takes the answer's bytes rather than waiting for EOF (the copied write end
        // holds that off), and the give-up uses a FIFO this test never opened (a copied read end would answer it).
        let answered = make_fifo("answered");
        // Opened here, non-blocking, so a reader exists before the write starts: a reader thread could be starved past
        // write_answer's 2 second give-up on a loaded machine.
        let mut reader = std::fs::OpenOptions::new()
            .read(true)
            .custom_flags(libc::O_NONBLOCK)
            .open(&answered)
            .unwrap();
        assert!(write_answer(&answered, "2. Next - bottom"));
        let mut answer = vec![0; "2. Next - bottom\n".len()];
        reader.read_exact(&mut answer).unwrap();
        assert_eq!(answer, b"2. Next - bottom\n");
        let unread = make_fifo("unread");
        let started = Instant::now();
        assert!(!write_answer(&unread, "x"));
        assert!(started.elapsed() >= Duration::from_secs(2));
        assert!(!write_answer(&dir.path().join("gone"), "x"));
    }

    #[test]
    fn pending_pick_text_follows_the_bash_pending_pick() {
        let dir = tempfile::tempdir().unwrap();
        let fifo = dir.path().join("result");
        let fifo_c = CString::new(fifo.as_os_str().as_bytes()).unwrap();
        // SAFETY: mkfifo on a NUL-terminated path.
        assert_eq!(unsafe { libc::mkfifo(fifo_c.as_ptr(), 0o600) }, 0);
        // A bash script named `ask`, run with argv[0] `voxcmd`, so its command line is `voxcmd ask pick`. Waits for the
        // script's first output: until it has exec'd, /proc/<pid>/cmdline is still the test binary's. The script then
        // blocks on the `read` builtin (stdin stays open) instead of a child, so killing it leaks nothing.
        std::fs::write(dir.path().join("ask"), "echo up; read _\n").unwrap();
        let mut asker = Command::new("bash")
            .current_dir(dir.path())
            .args(["-c", "exec -a voxcmd bash ask pick"])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let mut up = String::new();
        BufReader::new(asker.stdout.take().unwrap()).read_line(&mut up).unwrap();
        assert_eq!(up, "up\n", "the asker shell did not start");
        let mut bystander = Command::new("sleep").arg("30").spawn().unwrap();
        let state_file = dir.path().join("pending-pick.json");
        let text_of = |state: &str| {
            std::fs::write(&state_file, state).unwrap();
            pending_pick_text(&state_file)
        };
        let state = |pid: u32, fifo: &Path| format!(r#"{{"pid":{pid},"fifo":"{}","choices":"odd"}}"#, fifo.display());

        // Passed through unparsed (even a shape read_pending rejects), trailing newlines dropped.
        let asking = state(asker.id(), &fifo);
        assert_eq!(text_of(&format!("{asking}\n\n")), Some(asking.clone()));
        let numeric_text = format!(r#"{{"pid":"{}","fifo":"{}"}}"#, asker.id(), fifo.display());
        assert_eq!(text_of(&numeric_text), Some(numeric_text.clone()));

        assert_eq!(text_of(&state(bystander.id(), &fifo)), None, "pid is not an asker");
        assert_eq!(text_of(&state(asker.id(), &dir.path().join("gone"))), None, "no fifo");
        assert_eq!(text_of(&state(asker.id(), dir.path())), None, "fifo is a directory");
        assert_eq!(text_of(r#"{"fifo":"/x"}"#), None, "no pid");
        assert_eq!(text_of(&format!(r#"{{"pid":{}}}"#, asker.id())), None, "no fifo field");
        assert_eq!(text_of("not json"), None);
        assert_eq!(text_of(""), None);
        assert_eq!(pending_pick_text(&dir.path().join("absent.json")), None, "no file");

        asker.kill().unwrap();
        asker.wait().unwrap();
        bystander.kill().unwrap();
        bystander.wait().unwrap();
        assert_eq!(text_of(&asking), None, "asker exited");
    }

    /// A process named `qs`, as the bar's pid must be. It is a copy, so the name is the program's own.
    fn fake_bar(dir: &Path) -> Child {
        let path = dir.join("qs");
        std::fs::copy("/bin/sleep", &path).unwrap();
        // Copying races with forks on other test threads (ETXTBSY until they exec), so the start is retried.
        let deadline = Instant::now() + Duration::from_secs(10);
        loop {
            match Command::new(&path).arg("30").spawn() {
                Ok(child) => return child,
                Err(error) if error.kind() == std::io::ErrorKind::ExecutableFileBusy && Instant::now() < deadline => {
                    thread::sleep(Duration::from_millis(10));
                }
                Err(error) => panic!("{error}"),
            }
        }
    }

    #[test]
    fn a_bar_entry_is_pending_only_while_its_pid_is_a_bar() {
        let dir = tempfile::tempdir().unwrap();
        let mut bar = fake_bar(dir.path());
        let mut bystander = Command::new("sleep").arg("30").spawn().unwrap();
        // Until the copy has exec'd, /proc/<pid>/cmdline is still the test binary's.
        let deadline = Instant::now() + Duration::from_secs(10);
        while !is_bar(bar.id()) {
            assert!(Instant::now() < deadline, "the fake bar never started");
            thread::sleep(Duration::from_millis(10));
        }
        let state_file = dir.path().join("pending-pick.json");
        let text_of = |state: &str| {
            std::fs::write(&state_file, state).unwrap();
            pending_pick_text(&state_file)
        };
        let entry = |pid: u32, token: &str| format!(r#"{{"pid":{pid},"owner":"bar","token":"{token}","choices":[]}}"#);

        assert_eq!(text_of(&entry(bar.id(), "k1")), Some(entry(bar.id(), "k1")));
        assert_eq!(
            text_of(&entry(bystander.id(), "k1")),
            None,
            "pid reused by another program"
        );
        assert_eq!(text_of(&entry(bar.id(), "")), None, "no token");
        assert_eq!(
            text_of(&format!(r#"{{"pid":{},"owner":"bar"}}"#, bar.id())),
            None,
            "no token field"
        );
        assert_eq!(
            text_of(&format!(r#"{{"pid":{},"owner":"rofi","token":"k"}}"#, bar.id())),
            None,
            "unknown owner"
        );

        bar.kill().unwrap();
        bar.wait().unwrap();
        bystander.kill().unwrap();
        bystander.wait().unwrap();
        assert_eq!(text_of(&entry(bar.id(), "k1")), None, "the bar exited");
    }
}
