//! `voxcmd stop`, Stop Voice: the one key for any voice activity that will not end by itself (was `stop_voice`)
//!
//! The session goes first, so its watcher cannot open the microphone again: ending it flags the watcher's recording as
//! discarded, whatever the watcher is doing. Then every running sequence is flagged, the waiting ask is cancelled, and
//! whatever voxtype still records or transcribes is cancelled. A one-recording mode's recording (type mode's
//! dictation) is the exception: it is stopped and typed, and its watcher ends the session
//! (`session::dictation::stop_recording_locked`). A picker the bar published is cancelled only while a reply recording
//! is attached to it: one opened by key is the user's, not voice activity. The wake listener is flagged too: it drops a
//! run-in it is capturing and ends the child that has not begun its command.
use super::{voxtype_record, voxtype_state};
use crate::ask;
use crate::debug::debug;
use crate::exit::CliError;
use crate::paths;
use crate::route::sequence_run::process_start_time;
use crate::session::{self, SessionLock, dictation, text_of};
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
use std::time::Duration;

pub fn run() -> Result<(), CliError> {
    if dictation::stop_recording_locked(&SessionLock::take()) {
        return Ok(());
    }
    // First: a run-in's command may be about to begin.
    if let Some(listener) = wake_listener_pid() {
        flag(listener);
    }
    session::end_all("stopped", std::process::id());
    // Before the ask is cancelled, so the sequence it was asking for reads that answer as Stop Voice's.
    for pid in running_sequence_pids() {
        flag(pid);
    }
    if let Some(pending) = ask::read_pending() {
        match (pending.owner, &pending.fifo) {
            (ask::Owner::Ask, Some(fifo)) => {
                ask::write_answer(fifo, "");
            }
            (ask::Owner::Bar, _) if reply_watcher_running_for(&pending) => {
                let token = pending.token.clone().unwrap_or_default();
                debug("stop: cancelling the bar's picker, which a reply recording was answering");
                ask::qs_ipc_call(&["picker".as_ref(), "cancel".as_ref(), token.as_ref()]);
            }
            _ => {}
        }
    }
    // Under the lock a listen holds while it starts a recording, so a voice key pressed just before this is either
    // cancelled here or starts after it, never between the look and the cancel.
    let _lock = SessionLock::take();
    let state = voxtype_state();
    if state == "recording" || state == "transcribing" {
        debug(&format!("stop: cancelling the {state} voxtype"));
        voxtype_record("cancel", &[]);
    }
    Ok(())
}

pub(super) fn flag(pid: u32) {
    let _ = std::fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(paths::discard_flag(pid));
}

/// The wake listener that wrote `wake.json`, when it still runs.
fn wake_listener_pid() -> Option<u32> {
    let state: serde_json::Value = serde_json::from_slice(&std::fs::read(paths::wake_state()).ok()?).ok()?;
    let pid = state["pid"].as_u64()?.try_into().ok()?;
    let cmdline = std::fs::read(format!("/proc/{pid}/cmdline")).ok()?;
    is_wake_listener(&cmdline).then_some(pid)
}

/// `<voxcmd> wake listen`, as the unit runs it.
fn is_wake_listener(cmdline: &[u8]) -> bool {
    let mut args = cmdline.split(|&byte| byte == 0);
    let program = args.next().unwrap_or_default();
    let name = program.rsplit(|&byte| byte == b'/').next().unwrap_or_default();
    name.starts_with(b"voxcmd") && args.take(2).eq([&b"wake"[..], b"listen"])
}

/// A running listen watcher of this runtime dir: its pid, the handler it was started for and its command line.
pub(super) struct LiveWatcher {
    pub pid: u32,
    pub handler: String,
    cmdline: Vec<u8>,
}

impl LiveWatcher {
    /// It has read its transcript and runs what was said (`paths::watcher_marker`).
    pub fn is_routing(&self) -> bool {
        std::fs::read_to_string(paths::watcher_marker(self.pid)).is_ok_and(|held| held == paths::WATCHER_ROUTING)
    }
}

/// Every watcher of this user's voxcmd that runs now, matched by `XDG_RUNTIME_DIR` too, so a sandbox or a parallel
/// suite's watcher is not taken for this one's. Found in /proc, which a killed watcher cannot leave stale.
pub(super) fn live_watchers() -> Vec<LiveWatcher> {
    let Ok(entries) = std::fs::read_dir("/proc") else {
        return Vec::new();
    };
    let runtime_dir = paths::user_runtime_dir();
    entries
        .flatten()
        .filter_map(|entry| {
            let pid = entry.file_name().to_str()?.parse().ok()?;
            let proc_dir = entry.path();
            let cmdline = std::fs::read(proc_dir.join("cmdline")).ok()?;
            let handler = watcher_handler(&cmdline)?;
            let environ = std::fs::read(proc_dir.join("environ")).ok()?;
            (runtime_dir_of(&environ) == runtime_dir).then_some(LiveWatcher { pid, handler, cmdline })
        })
        .collect()
}

/// The handler of `<voxcmd> internal watch <handler> ...`, as `listen` starts it.
fn watcher_handler(cmdline: &[u8]) -> Option<String> {
    let mut args = cmdline.split(|&byte| byte == 0);
    let program = args.next().unwrap_or_default();
    let name = program.rsplit(|&byte| byte == b'/').next().unwrap_or_default();
    if !name.starts_with(b"voxcmd") || !args.by_ref().take(2).eq([&b"internal"[..], b"watch"]) {
        return None;
    }
    String::from_utf8(args.next()?.to_vec()).ok()
}

/// Flags `watcher`'s recording as discarded. A watcher removes its marker before its flag when it ends, so a flag
/// written while the marker is gone is for a watcher that is ending, and is taken back. Written first and checked
/// after: a watcher that ends in between removes the flag itself. Only a watcher SIGKILLed in the same instant leaves
/// one, and the next watcher with that pid clears it as it starts.
pub(super) fn flag_watcher(watcher: &LiveWatcher) {
    flag(watcher.pid);
    if !paths::watcher_marker(watcher.pid).exists() {
        let _ = std::fs::remove_file(paths::discard_flag(watcher.pid));
    }
}

/// A listen's watcher that will hand its transcript to `reply` is running for this user's voxcmd and answers `pending`:
/// the pending pick has a reply recording attached. A watcher pinned to an earlier pick (the bar reopened its picker)
/// is not attached to this one, since its reply is refused. The watcher outlives the recording while it hands the
/// answer over, which also counts.
fn reply_watcher_running_for(pending: &ask::PendingPick) -> bool {
    live_watchers()
        .iter()
        .any(|watcher| is_reply_watcher_for(&watcher.cmdline, pending))
}

/// `<voxcmd> internal watch reply <token> <private> <settings> [pin]`, as `listen` starts it, unpinned or pinned to
/// `pending`.
fn is_reply_watcher_for(cmdline: &[u8], pending: &ask::PendingPick) -> bool {
    let mut args = cmdline.split(|&byte| byte == 0);
    let program = args.next().unwrap_or_default();
    let name = program.rsplit(|&byte| byte == b'/').next().unwrap_or_default();
    let is_reply = name.starts_with(b"voxcmd") && args.by_ref().take(3).eq([&b"internal"[..], b"watch", b"reply"]);
    // After the handler: token, private flag, detector settings, then the pin.
    is_reply
        && args.nth(3).filter(|pin| !pin.is_empty()).is_none_or(|pin| {
            std::str::from_utf8(pin)
                .ok()
                .and_then(ask::PickId::parse)
                .is_some_and(|pin| pin.matches(pending))
        })
}

/// The `XDG_RUNTIME_DIR` a process started with, `/tmp` when unset or empty, as `paths::user_runtime_dir` reads it.
fn runtime_dir_of(environ: &[u8]) -> std::path::PathBuf {
    let value = environ
        .split(|&byte| byte == 0)
        .find_map(|entry| entry.strip_prefix(b"XDG_RUNTIME_DIR="))
        .filter(|value| !value.is_empty());
    value.map_or_else(
        || "/tmp".into(),
        |value| std::path::PathBuf::from(std::ffi::OsStr::from_bytes(value)),
    )
}

/// The pid of each sequence running now. A record whose process is gone, or is another one under a reused pid (its
/// start time differs), is stale and removed, as is a temp file that is not a write in progress by a running process
/// (a temp file that is whole and names another process than its writer, or an old one, or one whose writer is gone).
fn running_sequence_pids() -> Vec<u32> {
    let Ok(entries) = std::fs::read_dir(paths::sequence_dir()) else {
        return Vec::new();
    };
    let mut running = Vec::new();
    for entry in entries.flatten() {
        let path = entry.path();
        let is_temp = path.extension().is_some_and(|extension| extension == "tmp");
        if !is_temp && path.extension().is_none_or(|extension| extension != "json") {
            continue;
        }
        let alive = running_sequence_of(&path, is_temp);
        match alive {
            Some(pid) => running.push(pid),
            None => {
                let _ = std::fs::remove_file(&path);
            }
        }
    }
    running
}

/// The pid of the running sequence a record file or temp file stands for, if any.
fn running_sequence_of(path: &Path, is_temp: bool) -> Option<u32> {
    let text = match std::fs::read_to_string(path) {
        // The sequence renamed its temp file after the scan listed it: its published record is the same one.
        Err(error) if is_temp && error.kind() == std::io::ErrorKind::NotFound => {
            std::fs::read_to_string(path.with_extension(""))
        }
        read => read,
    }
    .unwrap_or_default();
    let record: serde_json::Value = serde_json::from_str(&text).unwrap_or_default();
    let pid = text_of(&record["pid"]).parse::<u32>().ok();
    let start = text_of(&record["start"]);
    match pid {
        Some(pid) if process_start_time(pid).is_some_and(|now| now == start) => Some(pid),
        // A temp file is a record still being written (see `OwnRecord::create`): the write is not yet whole, so
        // the pid comes from its name and only a fresh file counts. An older one is a killed sequence's.
        None if is_temp && written_within(path, Duration::from_secs(10)) => temp_writer(path),
        _ => None,
    }
}

/// The pid in a `<pid>.json.tmp` name, if that process is running.
fn temp_writer(path: &Path) -> Option<u32> {
    let pid = Path::new(path.file_stem()?)
        .file_stem()?
        .to_str()?
        .parse::<u32>()
        .ok()?;
    process_start_time(pid).map(|_| pid)
}

fn written_within(path: &Path, span: Duration) -> bool {
    std::fs::metadata(path)
        .and_then(|meta| meta.modified())
        .is_ok_and(|modified| modified.elapsed().is_ok_and(|age| age < span))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_temp_record_renamed_since_the_scan_is_judged_by_its_published_record() {
        let dir = tempfile::tempdir().unwrap();
        let pid = std::process::id();
        let record = format!(r#"{{"pid": {pid}, "start": "{}"}}"#, process_start_time(pid).unwrap());
        std::fs::write(dir.path().join(format!("{pid}.json")), record).unwrap();
        let listed = dir.path().join(format!("{pid}.json.tmp"));
        assert_eq!(running_sequence_of(&listed, true), Some(pid));
    }

    #[test]
    fn only_the_listener_s_own_command_line_is_flagged() {
        for (cmdline, is) in [
            (&b"/home/x/.local/bin/voxcmd\0wake\0listen\0"[..], true),
            (b"voxcmd\0wake\0listen\0", true),
            (b"voxcmd\0wake\0status\0", false),
            (b"voxcmd\0stop\0", false),
            (b"grep\0wake\0listen\0", false),
            (b"", false),
        ] {
            assert_eq!(is_wake_listener(cmdline), is, "{:?}", String::from_utf8_lossy(cmdline));
        }
    }
}
