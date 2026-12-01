//! the debug log, `HH:MM:SS.mmm voxcmd[pid] message` lines that the test suites grep and people read
//!
//! On while the log file exists or `VOXCMD_DEBUG` is set, so a user turns it on with `touch`.
//!
//! A run-in (`voice::wake_command`) withholds every line but its own, which hold no words.
use crate::paths;
use std::io::Write;
use std::sync::atomic::{AtomicBool, Ordering};

/// Set for the candidate hooks and asks of a run-in: a voxcmd or `firefox-tab` they run withholds its lines too, and
/// timers.sh offers no open words. Not for its actions: one may start an app, where every later voxcmd would be silent.
pub const WITHHELD_ENV: &str = "VOXCMD_DEBUG_WITHHELD";

static WITHHELD: AtomicBool = AtomicBool::new(false);

fn enabled() -> bool {
    std::env::var_os("VOXCMD_DEBUG").is_some_and(|value| !value.is_empty()) || paths::debug_log().exists()
}

/// From now on only `debug_wordless` logs. Not one check per line that could quote what was said: a hook's stderr or a
/// card's question quotes it too, and the next line added would leak without anyone noticing.
pub fn withhold() {
    WITHHELD.store(true, Ordering::SeqCst);
}

pub fn withheld() -> bool {
    WITHHELD.load(Ordering::SeqCst) || std::env::var_os(WITHHELD_ENV).is_some_and(|value| !value.is_empty())
}

pub fn debug(message: &str) {
    if !withheld() {
        debug_wordless(message);
    }
}

/// `debug` for a line that holds nothing of what was said or matched.
pub fn debug_wordless(message: &str) {
    if !enabled() {
        return;
    }
    let path = paths::debug_log();
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    let Ok(mut file) = std::fs::OpenOptions::new().create(true).append(true).open(path) else {
        return;
    };
    let time = jiff::Zoned::now().strftime("%H:%M:%S.%3f");
    let _ = writeln!(file, "{time} voxcmd[{}] {message}", std::process::id());
}
