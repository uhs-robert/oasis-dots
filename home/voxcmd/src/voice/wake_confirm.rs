//! `voxcmd internal wake-confirm <wav> [recording] [pause]` (alias `_wake-confirm`): whether a short recording (16 kHz mono
//! WAV) holds the wake word, from `voxtype transcribe` (was `wake_confirm` and `heard_wake_word`)
//!
//! voxcmd-wake asks it before a trigger starts a command, with the audio on stdin as `/dev/stdin`, and reads only the
//! exit code: prints `wake <words after it>` and exits 0, `not_wake` and exits 1, or `failed` and exits 2 when there is
//! no file, voxtype fails or outlasts `VOXCMD_WAKE_CONFIRM_TIMEOUT_SECS`. A clip cut during a dictation names the
//! recording it was heard in, whose ending it may be (`session::dictation::wake_heard`); `pause` says auto-stop
//! cut it at a pause rather than voxcmd-wake at a trigger. Nothing it heard is logged.
//!
//! Whisper gets the wake prompt (`voxtype-prompt --wake`, in the voxtype package): the daemon's prompt plus the sentence
//! the daemon leaves out; without that script the audio is still transcribed, just without the prompt.
use crate::debug::debug;
use crate::exit::CliError;
use crate::paths;
use crate::process;
use crate::session::dictation;
use crate::text::normalize::Replacements;
use crate::text::wake_word::WakeWords;
use std::ffi::OsStr;
use std::io::Write;
use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;

const SUBCOMMAND: &str = "internal wake-confirm";
const PROMPT_TIMEOUT: Duration = Duration::from_secs(3);

pub fn run(args: &[String]) -> Result<Option<String>, CliError> {
    let wav = args.first().map_or("", String::as_str);
    let recording = args.get(1).map_or("", String::as_str);
    // auto-stop cut the clip at a pause rather than voxcmd-wake at a trigger, which only changes what is logged.
    let log_as = if args.get(2).is_some_and(|cutter| cutter == "pause") {
        "pause check"
    } else {
        "wake confirm"
    };
    let transcript = if wav.is_empty() {
        None
    } else {
        // base.en, not the daemon's model: with the prompt the larger model heard the wake word in 20 of 300 clips that
        // were not.
        let model = std::env::var("VOXCMD_WAKE_CONFIRM_MODEL")
            .ok()
            .filter(|model| !model.is_empty())
            .unwrap_or_else(|| "base.en".to_string());
        transcribe(wav, &model, time_limit("VOXCMD_WAKE_CONFIRM_TIMEOUT_SECS"), log_as)
    };
    let Some(transcript) = transcript else {
        say("failed");
        // Exit 2 is "failed" to voxcmd-wake, not a usage error; the message stays empty so nothing goes to stderr.
        return Err(CliError::usage(SUBCOMMAND, ""));
    };
    let wake = WakeWords::from_env();
    let replacements = Replacements::load(&paths::config_dir().join("replacements.d"));
    let Some(rest) = wake.heard(&transcript, &replacements) else {
        debug(&format!("{log_as}: not the wake word"));
        say("not_wake");
        return Err(CliError::quiet(SUBCOMMAND));
    };
    debug(&format!("{log_as}: the wake word"));
    if !recording.is_empty() {
        dictation::wake_heard(&rest, recording, &wake);
    }
    Ok(Some(if rest.is_empty() {
        "wake".to_string()
    } else {
        format!("wake {rest}")
    }))
}

fn say(verdict: &str) {
    let _ = writeln!(std::io::stdout(), "{verdict}");
}

/// Runs its arguments (voxtype's, or `voxtype-prompt`'s) as a background job, with this shell as the leader of the
/// process group. The shell is what `die_with_parent` TERMs when this process dies; on that TERM it KILLs the whole
/// group, itself included, so a child voxtype started goes too (`kill -s KILL 0` because dash rejects the
/// `kill -- -$$` form). Not TERM: bash, which `voxtype-prompt` is, loses one that arrives while it forks. The clip
/// stays on stdin (`<&0`) because a background job of a non-interactive shell would otherwise get /dev/null.
const VOXTYPE_AS_GROUP_LEADER: &str = r#"trap 'kill -s KILL 0' TERM; "$@" <&0 & wait $!"#;

/// The program as a process group that ends with this process, however this process ends.
fn ending_with_this_process(program: impl AsRef<OsStr>) -> Command {
    let mut command = Command::new("sh");
    command.args(["-c", VOXTYPE_AS_GROUP_LEADER, "voxtype"]).arg(program);
    // The caller (voxcmd-wake) kills this process's group; the shell in front passes that on to the program's own
    // children.
    process::die_with_parent(&mut command);
    command
}

/// What voxtype heard in the clip with the wake prompt: "" for no speech, none when it failed or ran out of time. No
/// limit is none. `wake_command` transcribes with it too.
pub(super) fn transcribe(wav: &str, model: &str, limit: Option<Duration>, log_as: &str) -> Option<String> {
    let prompt = initial_prompt(log_as);
    let mut command = ending_with_this_process("voxtype");
    // -q keeps voxtype's INFO lines (which hold the transcript) out of the output; the progress lines stay on stdout.
    command.arg("-q");
    if is_downloaded(model, log_as) {
        command.args(["--model", model]);
    }
    if let Some(prompt) = prompt {
        command.args(["--initial-prompt", &prompt]);
    }
    command.args(["transcribe", wav]);
    match process::run_with_timeout_on_stdin(&mut command, limit) {
        Ok(outcome) if outcome.code() == Some(0) => Some(after_blank_line(&outcome.stdout)),
        _ => {
            debug(&format!("{log_as}: voxtype transcribe failed or timed out"));
            None
        }
    }
}

/// How long voxtype may transcribe, from an environment variable; none is no limit.
pub(super) fn time_limit(variable: &str) -> Option<Duration> {
    confirm_limit(std::env::var(variable).ok().as_deref())
}

/// How long voxtype may transcribe, read as bash's `timeout` read the setting: a number of seconds, decimals allowed,
/// with an optional s, m, h or d; 0 is no limit (none). Unset or unreadable, 6 s.
fn confirm_limit(setting: Option<&str>) -> Option<Duration> {
    let setting = setting.unwrap_or_default();
    let (number, unit_secs) = match setting.chars().last() {
        Some('s') => (&setting[..setting.len() - 1], 1.0),
        Some('m') => (&setting[..setting.len() - 1], 60.0),
        Some('h') => (&setting[..setting.len() - 1], 3600.0),
        Some('d') => (&setting[..setting.len() - 1], 86400.0),
        _ => (setting, 1.0),
    };
    let secs = number
        .parse::<f64>()
        .ok()
        .filter(|secs| secs.is_finite() && *secs >= 0.0);
    match secs.map(|secs| Duration::try_from_secs_f64(secs * unit_secs)) {
        Some(Ok(limit)) if limit.is_zero() => None,
        Some(Ok(limit)) => Some(limit),
        _ => Some(Duration::from_secs(6)),
    }
}

/// voxtype prints progress first ("Loading audio file: <path>", the format, samples, VAD), then a blank line and the
/// transcript, also with -q. Without the blank line it heard no speech.
fn after_blank_line(output: &str) -> String {
    let mut lines = output.split('\n');
    lines.by_ref().find(|line| line.is_empty());
    lines.collect::<Vec<_>>().join("\n").trim_end_matches('\n').to_string()
}

/// Whether the model's file is there. Without it voxtype would fail, so the daemon's model answers instead.
fn is_downloaded(model: &str, log_as: &str) -> bool {
    let data_home = std::env::var_os("XDG_DATA_HOME")
        .filter(|dir| !dir.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".local/share"));
    let model_file = data_home.join(format!("voxtype/models/ggml-{model}.bin"));
    let downloaded = model_file.is_file();
    if !downloaded {
        debug(&format!(
            "{log_as}: {} is missing, transcribing with the daemon's model",
            model_file.display()
        ));
    }
    downloaded
}

/// The wake prompt, from `voxtype-prompt --wake` on PATH. A non-zero exit (an unknown flag) counts as no prompt.
///
/// The prompt makes Whisper spell words near "cortana" as the wake word. Dropping it stops them (from 13.8% to 1.1% of
/// synthetic near-word clips accepted) but then hears the wake word of only 42% of unseen synthetic voices, against 87%
/// with it, so it stays (measured 2026-12-01).
fn initial_prompt(log_as: &str) -> Option<String> {
    let prompt = on_path("voxtype-prompt")
        .and_then(|script| {
            process::run_with_timeout(ending_with_this_process(script).arg("--wake"), PROMPT_TIMEOUT).ok()
        })
        .filter(|outcome| outcome.code() == Some(0))
        .map(|outcome| outcome.stdout.trim_end_matches('\n').to_string())
        .filter(|prompt| !prompt.is_empty());
    if prompt.is_none() {
        debug(&format!("{log_as}: no initial prompt, transcribing without it"));
    }
    prompt
}

fn on_path(name: &str) -> Option<PathBuf> {
    std::env::split_paths(&std::env::var_os("PATH")?)
        .map(|dir| dir.join(name))
        .find(|path| path.is_file() && crate::ask::is_executable(path))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::process::CommandExt;

    #[test]
    fn a_terminated_wrapper_takes_its_child_with_it_under_every_shell_installed() {
        for shell in ["sh", "bash", "dash"] {
            if on_path(shell).is_none() {
                continue;
            }
            let dir = tempfile::tempdir().unwrap();
            let pid_file = dir.path().join("child");
            let script = format!("sleep 30 & echo $! > '{}'; wait", pid_file.display());
            let mut wrapper = Command::new(shell);
            wrapper
                .args(["-c", VOXTYPE_AS_GROUP_LEADER, "wrapper", "sh", "-c", &script])
                .process_group(0);
            let mut wrapper = wrapper.spawn().unwrap();
            let deadline = std::time::Instant::now() + Duration::from_secs(5);
            while std::fs::read_to_string(&pid_file).unwrap_or_default().trim().is_empty()
                && std::time::Instant::now() < deadline
            {
                std::thread::sleep(Duration::from_millis(20));
            }
            let child: libc::pid_t = std::fs::read_to_string(&pid_file).unwrap().trim().parse().unwrap();
            // SAFETY: signals the wrapper this test spawned.
            unsafe { libc::kill(wrapper.id() as libc::pid_t, libc::SIGTERM) };
            wrapper.wait().unwrap();
            let deadline = std::time::Instant::now() + Duration::from_secs(5);
            // SAFETY: signal 0 only checks that the process exists.
            while unsafe { libc::kill(child, 0) } == 0 && std::time::Instant::now() < deadline {
                std::thread::sleep(Duration::from_millis(20));
            }
            assert_ne!(
                unsafe { libc::kill(child, 0) },
                0,
                "{shell}: the child outlived the wrapper"
            );
        }
    }

    #[test]
    fn the_limit_reads_as_bash_s_timeout_reads_it() {
        let secs = |secs: f64| Some(Duration::from_secs_f64(secs));
        for (setting, limit) in [
            ("1", secs(1.0)),
            ("6s", secs(6.0)),
            ("1m", secs(60.0)),
            ("2h", secs(7200.0)),
            ("1d", secs(86400.0)),
            ("1.5", secs(1.5)),
            ("0.5s", secs(0.5)),
            ("0", None),
            ("0s", None),
            ("0.0", None),
            ("", secs(6.0)),
            ("soon", secs(6.0)),
            ("s", secs(6.0)),
            ("-1", secs(6.0)),
            ("1x", secs(6.0)),
        ] {
            assert_eq!(confirm_limit(Some(setting)), limit, "{setting:?}");
        }
        assert_eq!(confirm_limit(None), secs(6.0));
    }

    #[test]
    fn the_transcript_is_what_follows_the_first_blank_line() {
        let output = "Loading audio file: \"/dev/stdin\"\nVAD: 0.54s speech\n\nCortana, stop.\n";
        assert_eq!(after_blank_line(output), "Cortana, stop.");
        assert_eq!(after_blank_line("Loading audio file: \"x\"\nNo speech detected.\n"), "");
        assert_eq!(after_blank_line("progress\n\nfirst\n\nsecond\n\n"), "first\n\nsecond");
    }
}
