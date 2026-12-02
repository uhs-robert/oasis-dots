//! `voxcmd internal wake-command [pick] < <wav>`: runs a run-in, a command said in one breath with the wake word
//! ("Cortana open firefox"), from its recording
//!
//! The contract, which the wake listener calls it by:
//! - stdin is the recording as a 16 kHz mono WAV file (a memfd: voxtype opens it again as `/dev/stdin`). It is released
//!   once transcribed, so a long command does not hold the audio.
//! - `pick` names the picker or card that was open when the recording began: `PickId::encode`'s text, or `-` for none.
//!   Without it, the one open when this starts counts.
//! - stdout gets one byte (`BEGAN`) right before the command begins or the question is answered, and nothing else. Give
//!   it a pipe to read that, or /dev/null. An asker's stderr is passed on, so stderr belongs on /dev/null.
//! - Before that byte the caller may end this: it only transcribes and routes. After it the caller must not, must not
//!   wait for it either, and is free to forget it: the command's question or action lives as long as it needs, and no
//!   deadline may cut it. A long action must not keep the caller busy.
//! - A card the command asks starts voxtype itself, for the spoken answer. So a pause drops a capture and never ends
//!   this; a recording that starts before the byte makes it end by itself (`NotFree`).
//! - The exit code is the answer, see `Ended`. Death by a signal has none, and ran nothing unless the byte came.
//! - Before the byte the prompt has 3 s, the transcription 6 s (`VOXCMD_WAKE_COMMAND_TIMEOUT_SECS`), the session lock 2 s
//!   (waited for at the start and after routing) and each hook its own limit.
//! - It may be killed at any moment and by any signal: the transcription ends with it. A TERM, INT or HUP also ends a
//!   hook or an action it runs; after a KILL those go on, as they do for any voxcmd.
//! - Stop Voice's `discard.<pid>` file stops it before the byte (`NotFree`), as it stops a sequence later. One already
//!   there when this starts is an earlier process's and is removed, so a caller that has just spawned it sends TERM.
//!
//! Only an exact match runs (`route::run_exact`), or a clear reply to the open question. A verb that takes open words
//! ("remind me ...", "solve ...") has no exact match (`Router::exact_match`), nor has a timer with a name. A target has
//! one when its words are whole words of one candidate (`resolve::the_one_named`), or with `target_match = "words"` when
//! it is no weak match.
//! All else ends silently: words a false wake took in must leave no toast and no log line. Lines here hold lengths
//! only, and from the transcript on `debug::withhold` keeps back every other.
use super::{time_scaled, voxtype_state, voxtype_write_mark, wake_confirm};
use crate::ask::reply::{self, RunInReply};
use crate::ask::{self, PickId};
use crate::debug::{self, debug_wordless};
use crate::paths;
use crate::process::{self, RemovedOnSignal, StopSignalsHeld};
use crate::route::runner;
use crate::session::{self, SessionLock};
use crate::text::normalize::normalize;
use crate::text::wake_word::WakeWords;
use std::cell::OnceCell;
use std::io::Write;
use std::path::PathBuf;
use std::process::ExitCode;

/// The model voice commands are transcribed with: on synthetic run-ins it routed 64% right, base.en 55%.
const MODEL: &str = "large-v3-turbo";
const LOG_AS: &str = "wake command";
/// The byte on stdout that says the command begins.
const BEGAN: &[u8] = b"b";
/// How long the session lock is waited for: a listen holds it briefly, so a longer wait is a stuck holder.
const LOCK_WAIT_SECS: f64 = 2.0;

/// How it ended; the value is the exit code. 3 is left out, as `exit::Exit` says.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Ended {
    /// A command began or a question was answered. A failed or declined command is this too: it reports itself.
    Ran = 0,
    /// No wake word, or no exact match after it, which a verb with open words never is. Also "never mind".
    NothingToRun = 1,
    /// The transcription failed or timed out, or the configuration cannot be read.
    Failed = 2,
    /// There was a command, but voxtype is busy or was since, a session is open, the question is not the same, or
    /// Stop Voice. An answer nobody read is this as well, after the byte. Busy at the start counts too, with nothing transcribed.
    NotFree = 4,
    /// The wake word and nothing after it: the caller may start the recording a bare wake word starts.
    WakeWordAlone = 5,
}

pub fn run(args: &[String]) -> ExitCode {
    let ended = hear(args.first().map(String::as_str));
    debug_wordless(&format!("{LOG_AS}: {ended:?}"));
    ExitCode::from(ended as u8)
}

fn hear(pick: Option<&str>) -> Ended {
    let signals_held = StopSignalsHeld::new();
    process::stop_on_hangup_too();
    let _discard_flag = OwnDiscardFlag::new();
    drop(signals_held);
    let start = Start::of(pick);
    if !start.still_holds() {
        return Ended::NotFree;
    }
    let limit = wake_confirm::time_limit("VOXCMD_WAKE_COMMAND_TIMEOUT_SECS");
    let Some(transcript) = wake_confirm::transcribe("/dev/stdin", MODEL, limit, LOG_AS) else {
        return Ended::Failed;
    };
    release_audio();
    debug::withhold();
    let Some(words) = command_words(&transcript, &WakeWords::from_env()) else {
        return Ended::NothingToRun;
    };
    debug_wordless(&format!(
        "{LOG_AS}: {} characters after the wake word",
        words.chars().count()
    ));
    if normalize(&words).is_empty() {
        // The transcription took seconds: a picker opened meanwhile is not the one the recording would answer.
        if ask::read_pending().as_ref().map(PickId::of) != start.pick {
            return Ended::NotFree;
        }
        return Ended::WakeWordAlone;
    }
    // Asked once: a command that began may itself open a session or a picker before its next step.
    let free = OnceCell::new();
    let may_run = || {
        *free.get_or_init(|| {
            let holds = start.still_holds();
            if holds {
                say_begun();
            }
            holds
        })
    };
    if let Some(pick) = &start.pick {
        return match reply::run_in(&words, pick, may_run) {
            RunInReply::Answered => Ended::Ran,
            RunInReply::Unclear => Ended::NothingToRun,
            RunInReply::Gone => Ended::NotFree,
        };
    }
    if runner::run_exact(&words, &may_run).is_err() {
        return Ended::Failed;
    }
    match free.get() {
        Some(true) => Ended::Ran,
        Some(false) => Ended::NotFree,
        None => Ended::NothingToRun,
    }
}

/// Points stdin at /dev/null. Only the transcription reads the recording, and a command may run for long.
fn release_audio() {
    use std::os::fd::AsRawFd;
    if let Ok(null) = std::fs::File::open("/dev/null") {
        // SAFETY: both descriptors are open, and dup2 replaces fd 0 in place.
        unsafe { libc::dup2(null.as_raw_fd(), 0) };
    }
}

fn say_begun() {
    let mut stdout = std::io::stdout();
    // A caller that has gone does not stop the command.
    let _ = stdout.write_all(BEGAN).and_then(|()| stdout.flush());
}

/// What follows the last wake word, as spoken; none without one. The wake word of an echoed prompt was not said, so
/// what follows that is no command either.
fn command_words(transcript: &str, wake: &WakeWords) -> Option<String> {
    // The added space lets a wake word that ends the transcript count.
    let words = wake.after_last_raw(&format!("{} ", wake.without_prompt_echo(transcript)))?;
    Some(words.trim_end().to_string())
}

/// What the run-in was said in. It runs only in the same: the words were not meant for what came since.
struct Start {
    /// Tells a recording that began and ended meanwhile, after which voxtype is idle again.
    voxtype_mark: Option<(i64, i64)>,
    pick: Option<PickId>,
}

impl Start {
    fn of(pick: Option<&str>) -> Self {
        Self {
            voxtype_mark: voxtype_write_mark(),
            pick: match pick {
                Some("-") => None,
                // Unreadable refuses everything, as it does a watcher's reply.
                Some(encoded) => Some(PickId::parse(encoded).unwrap_or_else(PickId::unreadable)),
                None => ask::read_pending().as_ref().map(PickId::of),
            },
        }
    }

    /// No session is ever open: the listener is paused while one is, so one open now opened since.
    fn still_holds(&self) -> bool {
        // A listen holds it while it starts a recording.
        let Some(lock) = SessionLock::take_within(time_scaled(LOCK_WAIT_SECS)) else {
            return false;
        };
        !paths::discard_flag(std::process::id()).exists()
            && voxtype_state() == "idle"
            && voxtype_write_mark() == self.voxtype_mark
            && session::state(&lock).is_none()
            && ask::read_pending().as_ref().map(PickId::of) == self.pick
    }
}

/// Stop Voice flags what this process runs with `discard.<pid>`. Removed however this ends: left behind, it would
/// stop a later process with the same pid.
struct OwnDiscardFlag {
    path: PathBuf,
    _on_signal: RemovedOnSignal,
}

impl OwnDiscardFlag {
    fn new() -> Self {
        let path = paths::discard_flag(std::process::id());
        let on_signal = RemovedOnSignal::new(&path);
        let _ = std::fs::remove_file(&path);
        Self {
            path,
            _on_signal: on_signal,
        }
    }
}

impl Drop for OwnDiscardFlag {
    fn drop(&mut self) {
        let _ = std::fs::remove_file(&self.path);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_command_is_what_follows_the_last_wake_word_said() {
        let wake = WakeWords::new("kortana|cortona");
        for (transcript, words) in [
            ("Cortana, open Firefox.", Some("open Firefox.")),
            ("Hey Cortana open Firefox", Some("open Firefox")),
            ("Kortana: do it, then go.", Some("do it, then go.")),
            ("So I said Cortana, open Firefox.", Some("open Firefox.")),
            ("Cortana. Cortana, open Firefox.", Some("open Firefox.")),
            ("Cortana close it. Kortana open Firefox", Some("open Firefox")),
            ("Cortana", Some("")),
            ("open Firefox, Cortana", Some("")),
            ("Cortana open Firefox. Cortana", Some("")),
            ("", None),
            ("Open Firefox.", None),
            ("Cortado, open Firefox.", None),
            ("Katana open Firefox", None),
            ("Cortanas open Firefox", None),
            // The wake prompt's sentence, whole, alone or around real words.
            ("Voice commands start with Cortana.", None),
            ("voice commands start with Kortana", None),
            (
                "I think out loud. Voice commands start with Cortana. Open Firefox.",
                None,
            ),
            (
                "Voice commands start with Cortana. Voice commands start with Cortana.",
                None,
            ),
            (
                "Voice commands start with Cortana. Cortana, open Firefox.",
                Some("open Firefox."),
            ),
        ] {
            assert_eq!(command_words(transcript, &wake).as_deref(), words, "{transcript:?}");
        }
        let echoed_after = command_words("Cortana, open Firefox. Voice commands start with Cortana.", &wake);
        assert_eq!(
            echoed_after.map(|words| normalize(&words)).as_deref(),
            Some("open firefox")
        );
    }
}
