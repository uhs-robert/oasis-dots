//! `voxcmd listen [--start-only]`: the voice key. Stops voxtype while it records, cancels it while it transcribes, drops
//! what a routing watcher has not begun while voxtype is idle; from idle, starts a recording into
//! the transcript file and leaves a detached watcher (`internal watch`) to route the transcript, to reply with it when
//! an ask is waiting, or to hear it as the open session's next turn (was `listen` and `listen_locked`)
//!
//! The whole listen holds the session lock, so a voice key pressed during a session turn and that turn's own next
//! listen never both start a recording. A voice key during a session takes it over: its watcher hears the next turn.
use super::{secs_setting, stop, voxtype_record, voxtype_state};
use crate::ask;
use crate::debug::debug;
use crate::exit::CliError;
use crate::notify::{self, Kind};
use crate::paths;
use crate::process;
use crate::session::mode::ModeSettings;
use crate::session::{self, SessionLock, text_of};
use serde_json::Value;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

/// What the watcher does with the transcript.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Handler {
    /// Route it as a command.
    Route,
    /// Answer the waiting ask with it.
    Reply,
    /// Hear it as the open session's next turn.
    SessionTurn,
}

impl Handler {
    pub fn name(self) -> &'static str {
        match self {
            Self::Route => "route",
            Self::Reply => "reply",
            Self::SessionTurn => "session_turn",
        }
    }
}

/// `voxcmd listen [--start-only | --cancel-only]`. Exit 1 when no recording could be started or stopped (with
/// `--start-only`, also when voxtype was not idle). `--cancel-only` is for a press that means cancel and never a
/// recording: it cancels a transcription and does nothing in any other state.
pub fn run(start_only: bool, cancel_only: bool) -> Result<(), CliError> {
    if cancel_only {
        // Under the lock a listen holds, so the state read here is the one the cancel acts on.
        let _lock = SessionLock::take();
        if voxtype_state() == "transcribing" {
            cancel_transcription(false);
        }
        return Ok(());
    }
    if listen(start_only, None) {
        Ok(())
    } else {
        Err(CliError::quiet("listen"))
    }
}

/// `listen --start-only` for an ask's reply recording, in this process: only from idle, never stopping a recording
/// someone else started (a confirm card's recording must not end one the user is making). With an owner file, the
/// watcher keeps its pid there while it owns the recording; without one, the watcher inherits this process's
/// `VOXCMD_RECORDING_OWNER_FILE`, as the bash listen's global did.
pub fn start_only(owner_file: Option<&Path>) -> bool {
    listen(true, owner_file)
}

/// A start-only reply recording for `pick`, which the caller saw open: the recording pins itself to it even when
/// another has replaced it since.
pub fn start_only_for(pick: ask::PendingPick) -> bool {
    listen_locked_for(&SessionLock::take(), true, None, std::process::id(), Some(pick))
}

fn listen(start_only: bool, owner_file: Option<&Path>) -> bool {
    listen_locked(&SessionLock::take(), start_only, owner_file, std::process::id())
}

/// The session's watcher to be, as the listen chose it.
struct SessionListen {
    /// What the recording is heard in (`session::mode_token`).
    token: String,
    mode: ModeSettings,
}

/// `listen` under a session lock the caller holds; `me` is the process the listen is for, which a session's own listen
/// hands the session from.
pub fn listen_locked(lock: &SessionLock, start_only: bool, owner_file: Option<&Path>, me: u32) -> bool {
    listen_locked_for(lock, start_only, owner_file, me, None)
}

/// `listen_locked` for the pick the caller saw, instead of the one the file holds by now.
fn listen_locked_for(
    lock: &SessionLock,
    start_only: bool,
    owner_file: Option<&Path>,
    me: u32,
    seen_pick: Option<ask::PendingPick>,
) -> bool {
    let state = voxtype_state();
    let for_reply = owner_file.is_some() || inherited_owner_file().is_some();
    debug(&format!(
        "listen: voxtype {state}{}{}",
        if for_reply { ", for a reply" } else { "" },
        if start_only { ", start only" } else { "" }
    ));
    if start_only && state != "idle" {
        return false;
    }
    match state.as_str() {
        "recording" => return voxtype_record("stop", &[]),
        "transcribing" => return cancel_transcription(start_only),
        "idle" if !start_only && press_on_a_watcher(lock) => return true,
        "idle" => {}
        _ => {
            notify::notify(Kind::Error, "voxcmd", &format!("voxtype is not ready ({state})"));
            return false;
        }
    }
    let _ = std::fs::create_dir_all(paths::runtime_dir());
    let mut session_listen = None;
    // Read once (or given): the handler choice and the reply's pin must name the same pick.
    let pending = seen_pick.or_else(ask::read_pending);
    let handler = match session::state(lock) {
        Some(session) => {
            if recording_transcript_pending(&session, me) {
                // A new recording would take the transcript file and the session from the watcher still to type it.
                debug("listen: a one-recording mode's watcher still has its transcript to hand over, not listening");
                let label = text_of(&session["label"]);
                notify::notify(Kind::Info, &format!("voxcmd: {label}"), "Still typing what was said");
                return false;
            }
            let mode = ModeSettings::of(&text_of(&session["integration"]));
            // A mode that takes the words itself or keeps them private (type mode) never has its dictation read as a
            // reply to an ask, which would log the words and could answer a card with them. The session's own next
            // turn ignores a pending pick too: as a reply it would not keep the session, and the pick stays for keys.
            if pending.is_some() && !mode.private && !mode.has_handler && !session::is_mine(&session, me) {
                Handler::Reply
            } else {
                session_listen = Some(SessionListen {
                    token: session::mode_token(&session),
                    mode,
                });
                Handler::SessionTurn
            }
        }
        None if pending.is_some() => Handler::Reply,
        None => Handler::Route,
    };
    let _ = std::fs::remove_file(paths::transcript());
    // From the recording's start until its watcher is the owner, session.json still names the watcher before it, so
    // voxcmd-wake would name that one as the recording a trigger was heard in; owner_handover tells it to wait.
    if session_listen.is_some() {
        session::update(lock, |fields| {
            fields.insert("owner_handover".into(), Value::Bool(true));
        });
    }
    let file_arg = format!("--file={}", paths::transcript().display());
    if !voxtype_record("start", &[&file_arg]) {
        notify::notify(Kind::Error, "voxcmd error", "voxtype record start failed");
        return false;
    }
    let pin = (handler == Handler::Reply)
        .then(|| pending.as_ref().map(ask::PickId::of))
        .flatten();
    let Some(watcher) = start_watcher(handler, session_listen.as_ref(), owner_file, pin.as_ref()) else {
        return false;
    };
    if session_listen.is_some() {
        session::set_owner(lock, watcher);
    }
    true
}

/// A press while voxtype transcribes drops the transcript: voxtype is cancelled and the routing watcher is flagged, so
/// whatever it read is not run (a cancel that lands after voxtype has begun typing cannot recall the text). Left
/// alone when a reply or a session turn is the one waiting for the transcript: those own their own cancel
/// (Stop Voice). One that has its transcript already is not waiting, so a new transcription is cancelled, and only
/// route watchers are flagged: flagging a reply or a turn would drop it. A start-only listen never cancels what
/// someone else started.
fn cancel_transcription(start_only: bool) -> bool {
    if start_only {
        return true;
    }
    let watchers = stop::live_watchers();
    let is_route = |watcher: &stop::LiveWatcher| watcher.handler == Handler::Route.name();
    if watchers
        .iter()
        .any(|watcher| !is_route(watcher) && !watcher.is_routing())
    {
        debug("listen: voxtype transcribes for a reply or a session turn, leaving it");
        return true;
    }
    // Flagged first: the watcher then sends no second cancel of its own that could reach a later recording.
    for watcher in watchers.iter().filter(|watcher| is_route(watcher)) {
        stop::flag_watcher(watcher);
    }
    debug("listen: cancelling the transcription");
    voxtype_record("cancel", &[])
}

/// A press while voxtype is idle but a route watcher still runs, with no ask, picker or session wanting the press for
/// a reply or a turn. A watcher that has read its transcript is flagged to drop the steps it has not begun (an action
/// already running finishes). One that has not is still waiting for its recording to show or its transcript: the press
/// is swallowed, since a flag would cancel that recording and a second recording would be orphaned. True when the
/// press was taken.
fn press_on_a_watcher(lock: &SessionLock) -> bool {
    let watchers: Vec<_> = stop::live_watchers()
        .into_iter()
        .filter(|watcher| watcher.handler == Handler::Route.name())
        .collect();
    if watchers.is_empty() || ask::read_pending().is_some() || session::state(lock).is_some() {
        return false;
    }
    for watcher in watchers.iter().filter(|watcher| watcher.is_routing()) {
        debug("listen: a watcher is still routing, discarding what it heard");
        stop::flag_watcher(watcher);
    }
    if watchers.iter().any(|watcher| !watcher.is_routing()) {
        debug("listen: a watcher is still starting or waiting for its transcript, leaving it");
    }
    true
}

/// A one-recording mode's recording is over (voxtype is idle when this is asked) and its watcher, some process other
/// than `me`, still owns the session: the transcript it wrote is not handled yet. Its own listen, after a turn heard
/// in another mode, may go on.
fn recording_transcript_pending(state: &Value, me: u32) -> bool {
    session::recording_owner_holds(state) && !session::is_mine(state, me)
}

/// `$VOXCMD_RECORDING_OWNER_FILE`, set by an ask for its reply recording's listen and passed on to its watcher.
pub fn inherited_owner_file() -> Option<PathBuf> {
    std::env::var_os("VOXCMD_RECORDING_OWNER_FILE")
        .filter(|file| !file.is_empty())
        .map(PathBuf::from)
}

/// Starts the watcher through the `setsid` binary, so it outlives this listen and the terminal or key binding that ran
/// it; the suites log and stub that `setsid` call. The session lock is close-on-exec, so the watcher never holds it.
/// Its pid, none when it could not start.
fn start_watcher(
    handler: Handler,
    session_listen: Option<&SessionListen>,
    owner_file: Option<&Path>,
    pin: Option<&ask::PickId>,
) -> Option<u32> {
    let mut command = Command::new("setsid");
    command.arg(ask::this_binary()).args(["internal", "watch"]);
    let (token, private) = session_listen.map_or(("-", false), |listen| (listen.token.as_str(), listen.mode.private));
    command
        .args([handler.name(), token, if private { "1" } else { "0" }])
        .arg(autostop_settings(handler, session_listen.map(|listen| &listen.mode)));
    if let Some(pin) = pin {
        command.arg(pin.encode());
    }
    command.stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    if let Some(owner_file) = owner_file {
        command.env("VOXCMD_RECORDING_OWNER_FILE", owner_file);
    }
    process::hear_stop_signals(&mut command);
    match command.spawn() {
        Ok(watcher) => {
            debug(&format!(
                "listen: recording started, watcher {} will {}",
                watcher.id(),
                handler.name()
            ));
            Some(watcher.id())
        }
        Err(error) => {
            // Nobody would hear this recording, and it would keep the microphone open.
            debug(&format!("listen: cannot start the watcher: {error}"));
            voxtype_record("cancel", &[]);
            notify::notify(Kind::Error, "voxcmd error", "the listener could not start");
            None
        }
    }
}

/// The detector setting that names the voxcmd checking a recording's pauses for its endings.
pub const PAUSE_CHECK_VOXCMD: &str = "VOXCMD_AUTOSTOP_PAUSE_CHECK_VOXCMD";

/// The auto-stop settings (`VAR=value` lines) for the watcher's detector. Computed here and passed as an argument, as
/// the bash listen did, so the detector starts with the recording; not as an environment, which the watcher's turn
/// would pass on to the overlay and pickers it starts. A reply has a lower speech minimum: "yes" is short. A session
/// listens unprompted, mostly to the room, so it wants more speech and a longer pause than a command, and the mode may
/// set its own (type mode's, which also cuts a long speech at its max).
pub fn autostop_settings(handler: Handler, mode: Option<&ModeSettings>) -> String {
    let or_session = |own: Option<&String>, name: &str, default: &str| match own {
        Some(own) if !own.is_empty() => own.clone(),
        _ => secs_setting(name, default),
    };
    match handler {
        Handler::Route => String::new(),
        Handler::Reply => format!(
            "VOXCMD_AUTOSTOP_MIN_SPEECH_SECS={}",
            secs_setting("VOXCMD_REPLY_MIN_SPEECH_SECS", "0.1")
        ),
        Handler::SessionTurn => {
            let mut settings = format!(
                "VOXCMD_AUTOSTOP_NO_SPEECH_SECS={}\nVOXCMD_AUTOSTOP_MIN_SPEECH_SECS={}\nVOXCMD_AUTOSTOP_SILENCE_SECS={}",
                or_session(
                    mode.map(|mode| &mode.listen_no_speech_secs),
                    "VOXCMD_SESSION_NO_SPEECH_SECS",
                    "10"
                ),
                secs_setting("VOXCMD_SESSION_MIN_SPEECH_SECS", "0.4"),
                or_session(
                    mode.map(|mode| &mode.listen_silence_secs),
                    "VOXCMD_SESSION_SILENCE_SECS",
                    "1.5"
                ),
            );
            if let Some(max) = mode.map(|mode| &mode.listen_max_secs).filter(|max| !max.is_empty()) {
                settings.push_str(&format!("\nVOXCMD_AUTOSTOP_MAX_SECS={max}"));
            }
            // A one-recording mode's spoken endings are checked at each pause, by this voxcmd; the watcher adds the
            // recording (`Detector::start`).
            if mode.is_some_and(|mode| mode.one_recording && !mode.endings.is_empty()) {
                settings.push_str(&format!("\n{PAUSE_CHECK_VOXCMD}={}", ask::this_binary().display()));
            }
            settings
        }
    }
}
