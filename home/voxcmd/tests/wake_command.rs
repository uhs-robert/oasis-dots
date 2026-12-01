//! `internal wake-command` end to end: the binary on a WAV, with a fake voxtype whose transcript the test chooses, and
//! stubs for the asker, setsid and the toasts. Each test drives one of its risks: what runs and what must leave no
//! trace, the state that changes while it transcribes or routes, the time limit, and being killed.
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::time::{Duration, Instant};

mod common;
mod executable;
use common::{gone_within, spawn_fake_asker};

const RAN: i32 = 0;
const NOTHING_TO_RUN: i32 = 1;
const FAILED: i32 = 2;
const NOT_FREE: i32 = 4;
const WAKE_WORD_ALONE: i32 = 5;

/// `secret` in a name or an output is what no log may show. `find` names one thing ("green table"), two ("blue box"),
/// nearly one ("lamp", a weak match) or none, which `report` takes; `broken`'s hook fails and quotes the target; `late` lets the test
/// change the state while it routes.
const TOOLS: &str = r#"
name = "Tools"
target_match = "words"
confirm_labels = ['^drop ']
verbs = [
  { action = "ok", match = 'do ok' },
  { action = "toast", match = 'secret toast' },
  { action = "fail", match = 'secret failure' },
  { action = "slow", match = 'slow work' },
  { action = "dictate", match = 'secret mode' },
  { action = "broken", match = 'secretly break {target}' },
  { action = "late", match = 'late {target}' },
  { action = "find", match = 'find {target}' },
  { action = "drop", match = 'drop {target}' },
]

[actions]
ok = { run = 'echo "ok spoken=$VOXCMD_SPOKEN withheld=${VOXCMD_DEBUG_WITHHELD-}" >> "$WORK/ran"', silent = true }
toast = 'echo toast >> "$WORK/ran"'
fail = 'echo "secret output"; echo "secret stderr" >&2; "$VOXCMD_SELF" reply "secret reply"; exit 1'
slow = { run = 'echo $$ > "$WORK/action-pid"; sleep 30', silent = true }
report = 'echo "secret report $VOXCMD_ARG_TARGET" | tee -a "$WORK/ran"; false'

[actions.broken]
run = 'echo broken >> "$WORK/ran"'
candidates = 'echo "no secret $VOXCMD_ARG_TARGET" >&2; exit 1'

[actions.late]
run = 'echo late >> "$WORK/ran"'
silent = true
candidates = ': > "$WORK/entered"; until [ -e "$WORK/release" ]; do sleep 0.02; done; echo thing'

[actions.find]
run = 'echo "find $VOXCMD_ID" >> "$WORK/ran"'
silent = true
candidates = '[ "$VOXCMD_NEAR_MISS" = 0 ] || echo near >> "$WORK/ran"; printf "1\tred lamp\n2\tred chair\n3\tgreen table\n4\tblue box\n5\tblue box\n"'
no_match = "report"

[actions.drop]
run = 'echo "drop $VOXCMD_ID" >> "$WORK/ran"'
silent = true
candidates = 'printf "1\tdrop secret\tsecret\n"'

[actions.dictate]
enter_mode = true

[mode]
label = "Secret mode"
"#;

/// Fuzzy target matching, the default, which also takes a piece of a label or letters scattered in it.
const PLAYER: &str = r#"
name = "Player"
verbs = [{ action = "play", match = 'play {target}' }]

[actions.play]
run = 'echo "play $VOXCMD_ID" >> "$WORK/ran"'
silent = true
candidates = 'echo "${VOXCMD_DEBUG_WITHHELD-}" > "$WORK/hook-withheld"; cat "$WORK/players"'
"#;

const PLAYERS: &str = "\
1\tSpotify music-player
2\tFirefox
3\tTimer 3\tgreen tea
4\tRob's WH-1000XM4 (Headphones)
5\tCode
6\tVisual Studio Code
7\tTwo lamps
8\tDesk lamp
9\tRadeon Stereo (Speakers)
10\tRadio\tradio one
11\tRadio Garden
12\tStudio Display (Speakers)
13\tTwin
14\ttwin
";

/// Open words, which nothing checks, and slots with a grammar of their own.
const OPEN: &str = r#"
name = "Open"
verbs = [
  { action = "note", match = 'note {target}' },
  { action = "note", match = 'reckon .+' },
  { action = "note", match = 'ponder [a-z]{1,9} things' },
  { action = "near", match = 'go {place:text} near {target}' },
  { action = "press", match = 'press it( {target})?' },
  { action = "level", match = 'level {number}( percent)?' },
  { action = "wait", match = 'wait {length:duration}' },
  { action = "near", match = 'visit {target}' },
]

[actions]
note = 'echo "secret note"; echo note >> "$WORK/ran"; exit 1'
press = { run = 'echo press >> "$WORK/ran"', silent = true }
level = { run = 'echo "level $VOXCMD_ARG_NUMBER" >> "$WORK/ran"', silent = true }
wait = { run = 'echo "wait $VOXCMD_ARG_LENGTH" >> "$WORK/ran"', silent = true }

[actions.near]
run = 'echo near >> "$WORK/ran"'
silent = true
candidates = 'echo home'
"#;

struct Setup {
    root: tempfile::TempDir,
}

impl Setup {
    fn new() -> Self {
        let root = tempfile::tempdir().unwrap();
        for dir in [
            "config/integrations",
            "runtime/voxtype",
            "runtime/voxcmd",
            "state",
            "bin",
            "stand-in",
            "work",
            "tmp",
            "data/voxtype/models",
        ] {
            std::fs::create_dir_all(root.path().join(dir)).unwrap();
        }
        let setup = Self { root };
        std::fs::write(setup.path().join("config/integrations/tools.toml"), TOOLS).unwrap();
        std::fs::write(setup.path().join("config/integrations/player.toml"), PLAYER).unwrap();
        std::fs::write(setup.work("players"), PLAYERS).unwrap();
        std::fs::write(setup.path().join("config/integrations/zopen.toml"), OPEN).unwrap();
        std::fs::write(setup.path().join("data/voxtype/models/ggml-large-v3-turbo.bin"), "").unwrap();
        let calls = setup.path().join("calls").display().to_string();
        // `transcribe` acts out TRANSCRIBE=fail|hang|wait (wait: until $WORK/release), else prints $TRANSCRIBE_TEXT as
        // voxtype prints a transcript. `record start` only logs.
        setup.script(
            "bin/voxtype",
            &format!(
                r#"echo "voxtype $*" >> '{calls}'
[ "$1" = -q ] || exit 0
for clip; do :; done
echo "clip $(head -c 4 "$clip")" >> '{calls}'
case "${{TRANSCRIBE-}}" in
fail) exit 1 ;;
hang) sleep 30 & echo $! > "$WORK/hang-child"; echo $$ > "$WORK/hang"; sleep 30 ;;
wait) : > "$WORK/entered"; until [ -e "$WORK/release" ]; do sleep 0.02; done ;;
esac
printf 'Loading audio file: "%s"\n' "$clip"
[ -z "${{TRANSCRIBE_TEXT-}}" ] || printf '\n%s\n' "$TRANSCRIBE_TEXT""#
            ),
        );
        setup.script("bin/voxtype-prompt", "echo \"stub prompt $1.\"");
        setup.script(
            "bin/setsid",
            &format!("echo \"setsid withheld=${{VOXCMD_DEBUG_WITHHELD-}} $*\" >> '{calls}'"),
        );
        setup.script("bin/notify-send", &format!("echo \"notify-send $*\" >> '{calls}'"));
        // Answers no.
        setup.script(
            "bin/ask",
            &format!("echo \"ask withheld=${{VOXCMD_DEBUG_WITHHELD-}} $*\" >> '{calls}'; exit 1"),
        );
        setup.script("stand-in/voxcmd", "exit 0");
        setup.script("stand-in/voxcmd-autostop", "exit 0");
        setup.set_state("idle");
        setup
    }

    fn path(&self) -> &Path {
        self.root.path()
    }

    fn runtime(&self) -> PathBuf {
        self.path().join("runtime/voxcmd")
    }

    fn work(&self, name: &str) -> PathBuf {
        self.path().join("work").join(name)
    }

    fn script(&self, name: &str, body: &str) {
        executable::write_executable(&self.path().join(name), &format!("#!/bin/sh\n{body}\n"));
    }

    fn command(&self, heard: &str, args: &[&str]) -> Command {
        let wav = self.work("clip.wav");
        std::fs::write(&wav, [&b"RIFF"[..], &[0; 40]].concat()).unwrap();
        let mut command = Command::new(env!("CARGO_BIN_EXE_voxcmd"));
        command
            .args(["internal", "wake-command"])
            .args(args)
            .env_clear()
            .env("PATH", format!("{}/bin:/usr/bin:/bin", self.path().display()))
            .env("HOME", "/nonexistent")
            .env("LC_ALL", "C")
            .env("WORK", self.path().join("work"))
            .env("TRANSCRIBE_TEXT", heard)
            .env("VOXCMD_CONFIG_DIR", self.path().join("config"))
            .env("VOXCMD_STAND_IN_BIN", self.path().join("stand-in/voxcmd"))
            .env("VOXCMD_AUTOSTOP_CMD", self.path().join("stand-in/voxcmd-autostop"))
            .env("VOXCMD_ASK_CMD", self.path().join("bin/ask"))
            .env("XDG_RUNTIME_DIR", self.path().join("runtime"))
            .env("XDG_STATE_HOME", self.path().join("state"))
            .env("XDG_DATA_HOME", self.path().join("data"))
            .env("XDG_CONFIG_HOME", self.path().join("xdg"))
            .env("TMPDIR", self.path().join("tmp"))
            .env("VOXCMD_DEBUG", "1")
            .env("VOXCMD_TIME_SCALE", "0.1")
            .stdin(std::fs::File::open(&wav).unwrap())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        command
    }

    /// The exit code; only the byte that says it began may be printed.
    fn hear_with(&self, heard: &str, args: &[&str]) -> i32 {
        let output = self.command(heard, args).output().unwrap();
        let ended = output.status.code().expect("it exits");
        let began = if ended == RAN { "b" } else { "" };
        assert_eq!(String::from_utf8_lossy(&output.stdout), began, "{heard:?}");
        assert_eq!(String::from_utf8_lossy(&output.stderr), "", "{heard:?}");
        ended
    }

    fn hear(&self, heard: &str) -> i32 {
        self.hear_with(heard, &[])
    }

    /// `hear`, with `meanwhile` run once the transcription (`TRANSCRIBE=wait`) or the hook of `late` has begun.
    fn hear_while(&self, heard: &str, args: &[&str], transcribing: bool, meanwhile: impl FnOnce()) -> i32 {
        let mut command = self.command(heard, args);
        if transcribing {
            command.env("TRANSCRIBE", "wait");
        }
        let mut child = command.spawn().unwrap();
        assert!(wait_for(|| self.work("entered").exists()), "it never began");
        meanwhile();
        std::fs::write(self.work("release"), "").unwrap();
        child.wait().unwrap().code().expect("it exits")
    }

    fn set_state(&self, state: &str) {
        std::fs::write(self.path().join("runtime/voxtype/state"), format!("{state}\n")).unwrap();
    }

    fn open_session(&self, owner: &Child) {
        let session = serde_json::json!({"kind": "tools", "integration": self.path().join("config/integrations/tools.toml"),
            "label": "Tools", "frame_id": "1", "owner": owner.id(), "owner_start": start_time_of(owner.id()), "stack": []});
        std::fs::write(self.runtime().join("session.json"), session.to_string()).unwrap();
    }

    /// An open ask of this kind, its FIFO, and its id as a caller names it.
    fn open_ask(&self, kind: &str) -> OpenAsk {
        let asker = spawn_fake_asker(self.path(), kind);
        let fifo = self.work(&format!("fifo-{}", asker.id()));
        let fifo_path = std::ffi::CString::new(fifo.to_str().unwrap()).unwrap();
        // SAFETY: mkfifo on a NUL-terminated path.
        assert_eq!(unsafe { libc::mkfifo(fifo_path.as_ptr(), 0o600) }, 0);
        let choices =
            [("1", "1. Lamp"), ("2", "2. Chair")].map(|(id, label)| serde_json::json!({"id": id, "label": label}));
        let mut pending = serde_json::json!({"pid": asker.id(), "fifo": fifo, "label": "Which secret?", "choices": choices,
            "listen_again": self.work("listen-again")});
        if kind == "confirm" {
            pending["kind"] = kind.into();
            pending["verb"] = "drop".into();
        }
        std::fs::write(self.work("listen-again"), "").unwrap();
        std::fs::write(self.runtime().join("pending-pick.json"), pending.to_string()).unwrap();
        let id = serde_json::json!({"pid": asker.id(), "owner": "ask", "fifo": fifo, "token": null}).to_string();
        let fifo = std::fs::OpenOptions::new()
            .read(true)
            .write(true)
            .custom_flags(libc::O_NONBLOCK)
            .open(fifo)
            .unwrap();
        OpenAsk { asker, fifo, id }
    }

    fn calls(&self) -> String {
        std::fs::read_to_string(self.path().join("calls")).unwrap_or_default()
    }

    fn debug_log(&self) -> String {
        std::fs::read_to_string(self.runtime().join("debug.log")).unwrap_or_default()
    }

    /// What ran since the last call.
    fn ran(&self) -> String {
        let ran = std::fs::read_to_string(self.work("ran")).unwrap_or_default();
        let _ = std::fs::remove_file(self.work("ran"));
        ran
    }

    /// Nothing that was said is kept anywhere: in no file of the runtime dir (the debug log) or TMPDIR, and there is no
    /// state (the no-match log). The fixture's own question is left out.
    fn assert_no_words_kept(&self, words: &[&str]) {
        for file in files_under(&self.path().join("runtime"))
            .into_iter()
            .chain(files_under(&self.path().join("tmp")))
            .filter(|file| !file.ends_with("pending-pick.json"))
        {
            let text = String::from_utf8_lossy(&std::fs::read(&file).unwrap()).to_lowercase();
            let name = file.display().to_string();
            for word in words {
                assert!(!text.contains(word), "{word:?} is in {name}:\n{text}");
            }
        }
        assert_eq!(files_under(&self.path().join("state")), Vec::<PathBuf>::new());
    }

    fn pid_in(&self, name: &str) -> i32 {
        let read = || std::fs::read_to_string(self.work(name)).ok()?.trim().parse().ok();
        assert!(wait_for(|| read().is_some()), "{name} never started");
        read().unwrap()
    }
}

struct OpenAsk {
    asker: Child,
    /// Held open both ways, so an answer can always be written and stays to be read.
    fifo: std::fs::File,
    id: String,
}

impl OpenAsk {
    /// What was answered so far, "" for nothing.
    fn answer(&self) -> String {
        use std::io::Read;
        let mut answer = [0; 64];
        let read = (&self.fifo).read(&mut answer).unwrap_or(0);
        String::from_utf8_lossy(&answer[..read]).into_owned()
    }
}

impl Drop for OpenAsk {
    fn drop(&mut self) {
        end(&mut self.asker);
    }
}

fn files_under(dir: &Path) -> Vec<PathBuf> {
    let mut files = Vec::new();
    for entry in std::fs::read_dir(dir).unwrap().flatten() {
        let kind = entry.file_type().unwrap();
        if kind.is_dir() {
            files.extend(files_under(&entry.path()));
        } else if kind.is_file() {
            files.push(entry.path());
        }
    }
    files
}

fn end(child: &mut Child) {
    let _ = child.kill();
    let _ = child.wait();
}

fn wait_for(done: impl Fn() -> bool) -> bool {
    let deadline = Instant::now() + Duration::from_secs(10);
    while !done() {
        if Instant::now() >= deadline {
            return false;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    true
}

fn start_time_of(pid: u32) -> String {
    let stat = std::fs::read_to_string(format!("/proc/{pid}/stat")).unwrap();
    stat.rsplit_once(") ")
        .unwrap()
        .1
        .split(' ')
        .nth(19)
        .unwrap()
        .to_string()
}

// ---- what runs ------------------------------------------------------------------------------------------------------

#[test]
fn an_exact_command_runs_as_a_spoken_one() {
    let setup = Setup::new();
    assert_eq!(setup.hear("Cortana, do okay."), NOTHING_TO_RUN);
    assert_eq!(setup.hear("Cortana, do OK."), RAN);
    assert_eq!(setup.ran(), "ok spoken=1 withheld=\n");
    let calls = setup.calls();
    assert!(
        calls.contains(
            "voxtype -q --model large-v3-turbo --initial-prompt stub prompt --wake. transcribe /dev/stdin\nclip RIFF\n"
        ),
        "{calls}"
    );
    assert!(!calls.contains("notify-send"), "{calls}");
    // A phrase voxcmd handles itself is an exact match too.
    assert_eq!(setup.hear("Cortana, what can I say?"), RAN);
    assert!(setup.calls().contains("No integration declares examples"));
    // The toast of a command that is not silent is shown, as for any command.
    assert_eq!(setup.hear("Cortana, secret toast."), RAN);
    assert_eq!(setup.ran(), "toast\n");
    assert!(setup.calls().contains("notify-send"));
}

#[test]
fn the_wake_word_decides_what_is_the_command() {
    let setup = Setup::new();
    for (heard, ended, ran) in [
        ("I told him so. Hey Cortana, do OK.", RAN, "ok spoken=1 withheld=\n"),
        ("Cortana. Cortana, do OK.", RAN, "ok spoken=1 withheld=\n"),
        (
            "Cortana, find green table. Cortana, do OK.",
            RAN,
            "ok spoken=1 withheld=\n",
        ),
        ("Kortana do OK", RAN, "ok spoken=1 withheld=\n"),
        (
            "Voice commands start with Cortana. Cortana, do OK.",
            RAN,
            "ok spoken=1 withheld=\n",
        ),
        ("Cortana", WAKE_WORD_ALONE, ""),
        ("Hey Cortana.", WAKE_WORD_ALONE, ""),
        ("do OK, Cortana", WAKE_WORD_ALONE, ""),
        ("", NOTHING_TO_RUN, ""),
        ("do OK", NOTHING_TO_RUN, ""),
        ("Cortado, do OK.", NOTHING_TO_RUN, ""),
        ("Katana do OK", NOTHING_TO_RUN, ""),
        ("Voice commands start with Cortana.", NOTHING_TO_RUN, ""),
        ("Voice commands start with Cortana. Do OK.", NOTHING_TO_RUN, ""),
        ("Cortana, never mind.", NOTHING_TO_RUN, ""),
    ] {
        assert_eq!(setup.hear(heard), ended, "{heard:?}");
        assert_eq!(setup.ran(), ran, "{heard:?}");
    }
    setup.assert_no_words_kept(&["do ok", "told", "green", "cortado", "never"]);
    assert!(!setup.calls().contains("notify-send"), "{}", setup.calls());
}

#[test]
fn words_that_are_no_exact_match_leave_no_trace() {
    let setup = Setup::new();
    for heard in [
        // No verb, and a near miss ("find" is there), whose hook a voice command would run.
        "Cortana, the secret meeting is on Friday.",
        "Cortana, please find green table now.",
        // Two candidates, and a weak one, which would open the picker.
        "Cortana, find the blue box.",
        "Cortana, find lamp.",
        // A target found nowhere: the integration's own report quotes it.
        "Cortana, find the secret diary.",
        // A hook that fails and quotes the target.
        "Cortana, secretly break the secret diary.",
        // The end of ordinary talk, which a correction retry would run.
        "Cortana, the secret meeting is on Friday no wait do OK.",
        "Cortana, she said actually do OK.",
        "Cortana, um do OK.",
        "Cortana, the secret meeting no wait do OK and then do OK.",
        // Sequences: no first step, and one that is refused (over five steps).
        "Cortana, the secret meeting and then do OK.",
        "Cortana, do OK and then do OK and then do OK and then do OK and then do OK and then do OK.",
    ] {
        assert_eq!(setup.hear(heard), NOTHING_TO_RUN, "{heard:?}");
        assert_eq!(setup.ran(), "", "{heard:?}");
    }
    let calls = setup.calls();
    for trace in ["notify-send", "ask ", "setsid"] {
        assert!(!calls.contains(trace), "{calls}");
    }
    setup.assert_no_words_kept(&[
        "secret", "meeting", "friday", "green", "blue", "lamp", "diary", "tools", "find", "break", "actually",
    ]);
    // It logs that it ran, with lengths, so that the silence above is not a log that is off.
    let log = setup.debug_log();
    assert!(log.contains("wake command: 32 characters after the wake word"), "{log}");
    assert_eq!(log.matches("wake command: NothingToRun").count(), 12, "{log}");
    assert!(!setup.path().join("state/voxcmd").exists());
}

#[test]
fn a_target_names_the_one_candidate_that_has_all_its_words() {
    let setup = Setup::new();
    for (heard, ran) in [
        // A label, in any case and punctuation, and a match text.
        ("Cortana, play Firefox.", "play 2\n"),
        ("Cortana, play Spotify, music player!", "play 1\n"),
        ("Cortana, play green tea.", "play 3\n"),
        // Whole words of one, in any order, of its label and its match text.
        ("Cortana, play Spotify.", "play 1\n"),
        ("Cortana, play player music.", "play 1\n"),
        ("Cortana, play tea.", "play 3\n"),
        ("Cortana, play tea timer.", "play 3\n"),
        ("Cortana, play WH-1000XM4.", "play 4\n"),
        ("Cortana, play Rob's headphones.", "play 4\n"),
        // "lamps" has the letters of "lamp", but not the word.
        ("Cortana, play lamp.", "play 8\n"),
        // A name that is also a word of another's, as a label and beside a longer match text.
        ("Cortana, play code.", "play 5\n"),
        ("Cortana, play radio.", "play 10\n"),
        // Scattered letters, the start of a word, a word that is not there.
        ("Cortana, play sly.", ""),
        ("Cortana, play tic.", ""),
        ("Cortana, play Fire.", ""),
        ("Cortana, play Firefox now.", ""),
        // A word of two, and a name of two.
        ("Cortana, play speakers.", ""),
        ("Cortana, play twin.", ""),
    ] {
        let ended = if ran.is_empty() { NOTHING_TO_RUN } else { RAN };
        assert_eq!((setup.hear(heard), setup.ran().as_str()), (ended, ran), "{heard:?}");
    }
    assert!(!setup.calls().contains("notify-send"), "{}", setup.calls());
    setup.assert_no_words_kept(&[
        "sly", "spotify", "firefox", "tea", "play", "speakers", "twin", "1000xm4",
    ]);
}

#[test]
fn a_verb_that_takes_open_words_is_no_exact_match() {
    let setup = Setup::new();
    for (heard, ran) in [
        ("Cortana, note the secret thing.", ""),
        ("Cortana, reckon that secret.", ""),
        ("Cortana, ponder secret things.", ""),
        // Candidates check one of its two slots.
        ("Cortana, go secretly near home.", ""),
        ("Cortana, press it three secret times.", ""),
        // A slot that took no part, one with a grammar, one that candidates check.
        ("Cortana, press it.", "press\n"),
        ("Cortana, level 30 percent.", "level 30\n"),
        ("Cortana, wait five minutes.", "wait 300\n"),
        ("Cortana, visit home.", "near\n"),
    ] {
        let ended = if ran.is_empty() { NOTHING_TO_RUN } else { RAN };
        assert_eq!((setup.hear(heard), setup.ran().as_str()), (ended, ran), "{heard:?}");
    }
    assert!(!setup.calls().contains("notify-send"), "{}", setup.calls());
    setup.assert_no_words_kept(&["secret", "reckon", "ponder"]);
}

#[test]
fn only_candidate_hooks_and_asks_withhold_their_debug_lines() {
    let setup = Setup::new();
    assert_eq!(setup.hear("Cortana, play Firefox."), RAN);
    assert_eq!(std::fs::read_to_string(setup.work("hook-withheld")).unwrap(), "1\n");
    // An app the action starts would carry the variable for good.
    assert_eq!(setup.hear("Cortana, do OK."), RAN);
    assert!(setup.ran().contains("withheld=\n"));
    let mut inherited = setup.command("Cortana, do OK.", &[]);
    inherited.env("VOXCMD_DEBUG_WITHHELD", "1").status().unwrap();
    assert_eq!(setup.ran(), "ok spoken=1 withheld=\n");
    assert_eq!(setup.hear("Cortana, drop secret."), RAN);
    assert!(setup.calls().contains("ask withheld=1 "), "{}", setup.calls());
}

#[test]
fn it_says_it_began_before_it_acts_and_lives_on_without_its_caller() {
    use std::io::Read;
    let setup = Setup::new();
    let mut child = setup.command("Cortana, slow work.", &[]).spawn().unwrap();
    let mut stdout = child.stdout.take().unwrap();
    let mut byte = [0];
    stdout.read_exact(&mut byte).unwrap();
    assert_eq!(&byte, b"b");
    // The action runs for long, and the caller has stopped listening.
    drop(stdout);
    let action = setup.pid_in("action-pid");
    assert!(!gone_within(action, Duration::from_millis(100)));
    assert!(child.try_wait().unwrap().is_none());
    // SAFETY: signals the process this test spawned.
    unsafe { libc::kill(i32::try_from(child.id()).unwrap(), libc::SIGTERM) };
    child.wait().unwrap();

    // A caller that has gone before the byte does not stop it.
    let setup = Setup::new();
    let mut command = setup.command("Cortana, do OK.", &[]);
    let mut child = command.env("TRANSCRIBE", "wait").spawn().unwrap();
    assert!(wait_for(|| setup.work("entered").exists()));
    drop(child.stdout.take());
    std::fs::write(setup.work("release"), "").unwrap();
    assert_eq!(
        (child.wait().unwrap().code(), setup.ran().is_empty()),
        (Some(RAN), false)
    );
}

#[test]
fn a_sequence_stops_silently_at_the_first_step_that_is_no_exact_match() {
    let setup = Setup::new();
    assert_eq!(setup.hear("Cortana, do OK and then find green table."), RAN);
    assert_eq!(setup.ran(), "ok spoken=1 withheld=\nfind 3\n");
    assert_eq!(setup.hear("Cortana, do OK and then the secret meeting."), RAN);
    assert_eq!(setup.ran(), "ok spoken=1 withheld=\n");
    assert!(!setup.calls().contains("notify-send"), "{}", setup.calls());
    setup.assert_no_words_kept(&["secret", "green"]);
}

#[test]
fn what_asks_first_still_asks_and_what_fails_still_says_so() {
    let setup = Setup::new();
    assert_eq!(setup.hear("Cortana, drop secret."), RAN);
    assert_eq!(setup.ran(), "");
    let calls = setup.calls();
    // The asker, a process of its own, withholds its lines too.
    assert!(
        calls.contains("ask withheld=1 confirm --verb drop --listen Drop drop secret?\n"),
        "{calls}"
    );
    assert_eq!(setup.hear("Cortana, secret failure."), RAN);
    assert!(setup.calls().contains("voxcmd failed"), "{}", setup.calls());
    setup.assert_no_words_kept(&["secret", "drop", "tools", "confirm"]);
}

#[test]
fn a_mode_opens_and_its_listener_logs_as_ever() {
    let setup = Setup::new();
    assert_eq!(setup.hear("Cortana, secret mode."), RAN);
    assert!(
        setup.calls().contains("voxtype record start --file="),
        "{}",
        setup.calls()
    );
    // Detached, so it may come after the exit.
    let listens = || {
        setup
            .calls()
            .lines()
            .any(|call| call.starts_with("setsid withheld= ") && call.contains("internal watch session_turn 1:tools:"))
    };
    assert!(wait_for(listens), "{}", setup.calls());
}

// ---- replies --------------------------------------------------------------------------------------------------------

#[test]
fn it_answers_the_open_card_or_picker_and_routes_nothing() {
    for (kind, heard, written) in [
        ("confirm", "Cortana, yes.", "yes\n"),
        ("confirm", "Cortana, no.", "no\n"),
        ("pick", "Cortana, the second one.", "2. Chair\n"),
        ("pick", "Cortana, lamp.", "1. Lamp\n"),
        ("pick", "Cortana, cancel.", "\n"),
    ] {
        for named in [true, false] {
            let setup = Setup::new();
            let ask = setup.open_ask(kind);
            let args = if named { vec![ask.id.as_str()] } else { vec![] };
            assert_eq!(setup.hear_with(heard, &args), RAN, "{heard:?}");
            assert_eq!(ask.answer(), written, "{heard:?}");
            assert_eq!(setup.ran(), "");
            setup.assert_no_words_kept(&["yes", "second", "lamp", "chair", "secret"]);
        }
    }
}

#[test]
fn an_unclear_reply_says_nothing_and_does_not_listen_again() {
    for kind in ["confirm", "pick"] {
        let setup = Setup::new();
        let ask = setup.open_ask(kind);
        for heard in ["Cortana, do OK.", "Cortana, the secret meeting."] {
            assert_eq!(setup.hear_with(heard, &[&ask.id]), NOTHING_TO_RUN, "{heard:?}");
        }
        assert_eq!((setup.ran(), ask.answer()), (String::new(), String::new()));
        assert!(
            setup.work("listen-again").exists(),
            "the one more listen is the voice reply's"
        );
        let calls = setup.calls();
        assert!(!calls.contains("notify-send") && !calls.contains("record"), "{calls}");
        setup.assert_no_words_kept(&["secret", "do ok"]);
    }
}

// ---- the state it was said in -----------------------------------------------------------------------------------------

#[test]
fn it_refuses_to_start_unless_free_and_transcribes_nothing() {
    let setup = Setup::new();
    for state in ["recording", "transcribing", ""] {
        setup.set_state(state);
        assert_eq!(setup.hear("Cortana, do OK."), NOT_FREE, "{state:?}");
    }
    setup.set_state("idle");
    let mut owner = Command::new("sleep").arg("30").spawn().unwrap();
    setup.open_session(&owner);
    assert_eq!(setup.hear("Cortana, do OK."), NOT_FREE);
    end(&mut owner);
    std::fs::remove_file(setup.runtime().join("session.json")).unwrap();
    // Another pick than the one named, or one where none was, or an id that cannot be read.
    let gone = setup.open_ask("confirm").id.clone();
    assert_eq!(setup.hear_with("Cortana, yes.", &[&gone]), NOT_FREE);
    let _open = setup.open_ask("confirm");
    for pick in [gone.as_str(), "-", "unreadable"] {
        assert_eq!(setup.hear_with("Cortana, yes.", &[pick]), NOT_FREE, "{pick}");
    }
    assert!(!setup.calls().contains("transcribe"), "{}", setup.calls());
    assert_eq!(setup.ran(), "");
}

/// Makes a change and returns what must live on for it to last.
type Change = Box<dyn Fn(&Setup) -> Option<Box<dyn std::any::Any>>>;

/// What may change while it works, each undoing `Start`.
fn each_change() -> Vec<(&'static str, Change)> {
    vec![
        (
            "voxtype records",
            Box::new(|setup| {
                setup.set_state("recording");
                None
            }),
        ),
        (
            "voxtype recorded and is idle again",
            Box::new(|setup| {
                setup.set_state("recording");
                std::thread::sleep(Duration::from_millis(20));
                setup.set_state("idle");
                None
            }),
        ),
        (
            "a session opens",
            Box::new(|setup| {
                let owner = KilledOnDrop(Command::new("sleep").arg("30").spawn().unwrap());
                setup.open_session(&owner.0);
                Some(Box::new(owner))
            }),
        ),
        (
            "a card opens",
            Box::new(|setup| Some(Box::new(setup.open_ask("confirm")))),
        ),
    ]
}

struct KilledOnDrop(Child);

impl Drop for KilledOnDrop {
    fn drop(&mut self) {
        end(&mut self.0);
    }
}

#[test]
fn a_change_while_it_transcribes_leaves_the_command_undone() {
    for (change, make) in each_change() {
        let setup = Setup::new();
        let mut made = None;
        let ended = setup.hear_while("Cortana, do OK.", &[], true, || made = make(&setup));
        assert_eq!((ended, setup.ran().as_str()), (NOT_FREE, ""), "{change}");
        assert!(!setup.calls().contains("notify-send"), "{change}: {}", setup.calls());
    }
    let setup = Setup::new();
    assert_eq!(setup.hear_while("Cortana, do OK.", &[], true, || {}), RAN, "no change");
}

#[test]
fn a_change_while_it_routes_leaves_the_command_undone() {
    for (change, make) in each_change() {
        let setup = Setup::new();
        let mut made = None;
        let ended = setup.hear_while("Cortana, late thing.", &[], false, || made = make(&setup));
        assert_eq!((ended, setup.ran().as_str()), (NOT_FREE, ""), "{change}");
    }
    let setup = Setup::new();
    assert_eq!(
        setup.hear_while("Cortana, late thing.", &[], false, || {}),
        RAN,
        "no change"
    );
}

#[test]
fn a_yes_never_answers_once_the_state_has_changed() {
    let setup = Setup::new();
    let mut opened = None;
    // With no card open when it was said, "yes" is a command, and no exact match.
    let ended = setup.hear_while("Cortana, yes.", &[], true, || opened = Some(setup.open_ask("confirm")));
    assert_eq!(ended, NOTHING_TO_RUN);
    assert_eq!(opened.unwrap().answer(), "");

    let setup = Setup::new();
    let first = setup.open_ask("confirm");
    let mut second = None;
    let ended = setup.hear_while("Cortana, yes.", &[&first.id], true, || {
        second = Some(setup.open_ask("confirm"));
    });
    assert_eq!(ended, NOT_FREE);
    assert_eq!(
        (first.answer(), second.unwrap().answer()),
        (String::new(), String::new())
    );

    let setup = Setup::new();
    let card = setup.open_ask("confirm");
    let ended = setup.hear_while("Cortana, yes.", &[&card.id], true, || setup.set_state("recording"));
    assert_eq!((ended, card.answer()), (NOT_FREE, String::new()), "voxtype records");
    let calls = setup.calls();
    assert!(!calls.contains("notify-send"), "{calls}");
}

// ---- failing and being killed -----------------------------------------------------------------------------------------

#[test]
fn a_transcription_that_fails_or_hangs_is_a_failure() {
    let setup = Setup::new();
    let failed = setup
        .command("Cortana, do OK.", &[])
        .env("TRANSCRIBE", "fail")
        .status()
        .unwrap();
    assert_eq!(failed.code(), Some(FAILED));
    let started = Instant::now();
    let hung = setup
        .command("Cortana, do OK.", &[])
        .env("TRANSCRIBE", "hang")
        .env("VOXCMD_WAKE_COMMAND_TIMEOUT_SECS", "1")
        .status()
        .unwrap();
    assert_eq!(hung.code(), Some(FAILED));
    assert!(started.elapsed() < Duration::from_secs(5), "{:?}", started.elapsed());
    for left in ["hang", "hang-child"] {
        assert!(
            gone_within(setup.pid_in(left), Duration::from_secs(2)),
            "{left} outlived the limit"
        );
    }
    assert_eq!(setup.ran(), "");
    assert!(!setup.calls().contains("notify-send"), "{}", setup.calls());
}

const STOP_SIGNALS: [libc::c_int; 4] = [libc::SIGTERM, libc::SIGINT, libc::SIGHUP, libc::SIGKILL];

/// Kills a wake-command, alone or with its group, once `pid_files` are there; every process they name must go.
fn killed_leaves_nothing(heard: &str, env: (&str, &str), signal: libc::c_int, pid_files: &[&str]) {
    use std::os::unix::process::CommandExt;
    for whole_group in [false, true] {
        let setup = Setup::new();
        setup.script(
            "bin/voxtype-prompt",
            "[ \"${PROMPT-}\" != hang ] || { sleep 30 & echo $! > \"$WORK/hang-child\"; echo $$ > \"$WORK/hang\"; sleep 30; }; echo prompt",
        );
        let mut child = setup
            .command(heard, &[])
            .env(env.0, env.1)
            .process_group(0)
            .spawn()
            .unwrap();
        let pids: Vec<i32> = pid_files.iter().map(|file| setup.pid_in(file)).collect();
        let flag = setup.runtime().join(format!("discard.{}", child.id()));
        let pid = i32::try_from(child.id()).unwrap();
        // SAFETY: signals the process this test spawned, or the group it leads.
        unsafe { libc::kill(if whole_group { -pid } else { pid }, signal) };
        assert_eq!(child.wait().unwrap().code(), None, "it ends by the signal");
        for pid in pids {
            assert!(
                gone_within(pid, Duration::from_secs(3)),
                "signal {signal} (group: {whole_group}) left {pid_files:?} running"
            );
        }
        assert_eq!(setup.ran(), "");
        assert!(!flag.exists());
    }
}

#[test]
fn killed_while_it_transcribes_it_leaves_no_child() {
    for signal in STOP_SIGNALS {
        killed_leaves_nothing("", ("TRANSCRIBE", "hang"), signal, &["hang", "hang-child"]);
    }
}

#[test]
fn killed_while_it_fetches_the_prompt_it_leaves_no_child() {
    for signal in STOP_SIGNALS {
        killed_leaves_nothing("", ("PROMPT", "hang"), signal, &["hang", "hang-child"]);
    }
}

#[test]
fn a_stop_ends_the_action_it_runs() {
    for signal in [libc::SIGTERM, libc::SIGINT, libc::SIGHUP] {
        killed_leaves_nothing("Cortana, slow work.", ("UNUSED", ""), signal, &["action-pid"]);
    }
}

#[test]
fn stop_voice_s_flag_stops_it_before_it_begins() {
    for (heard, transcribing) in [("Cortana, do OK.", true), ("Cortana, late thing.", false)] {
        let setup = Setup::new();
        let mut command = setup.command(heard, &[]);
        if transcribing {
            command.env("TRANSCRIBE", "wait");
        }
        let child = command.spawn().unwrap();
        assert!(wait_for(|| setup.work("entered").exists()));
        std::fs::write(setup.runtime().join(format!("discard.{}", child.id())), "").unwrap();
        std::fs::write(setup.work("release"), "").unwrap();
        let output = child.wait_with_output().unwrap();
        assert_eq!(
            (output.status.code(), setup.ran().as_str()),
            (Some(NOT_FREE), ""),
            "{heard}"
        );
        assert!(output.stdout.is_empty(), "{heard}");
    }
}

#[test]
fn a_session_lock_that_is_never_let_go_is_not_waited_out() {
    let setup = Setup::new();
    let lock_file = || {
        let file = std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(setup.runtime().join("session.lock"))
            .unwrap();
        // SAFETY: flock on a descriptor this test owns.
        assert_eq!(
            unsafe { libc::flock(std::os::fd::AsRawFd::as_raw_fd(&file), libc::LOCK_EX) },
            0
        );
        file
    };
    let ended_in_time = |mut child: Child| {
        let in_time = wait_for(|| gone_within(i32::try_from(child.id()).unwrap(), Duration::ZERO));
        if !in_time {
            end(&mut child);
            panic!("it waits for the lock");
        }
        assert_eq!(child.wait().unwrap().code(), Some(NOT_FREE));
        assert_eq!(setup.ran(), "");
    };
    let held = lock_file();
    ended_in_time(setup.command("Cortana, do OK.", &[]).spawn().unwrap());
    assert!(!setup.calls().contains("transcribe"));
    drop(held);
    let mut command = setup.command("Cortana, do OK.", &[]);
    let child = command.env("TRANSCRIBE", "wait").spawn().unwrap();
    assert!(wait_for(|| setup.work("entered").exists()));
    let _held = lock_file();
    std::fs::write(setup.work("release"), "").unwrap();
    ended_in_time(child);
}

#[test]
fn stop_voice_s_flag_goes_with_it_however_it_ends() {
    for signal in [None, Some(libc::SIGTERM)] {
        let setup = Setup::new();
        let mut command = setup.command("Cortana, do OK.", &[]);
        let mut child = command.env("TRANSCRIBE", "wait").spawn().unwrap();
        assert!(wait_for(|| setup.work("entered").exists()));
        let flag = setup.runtime().join(format!("discard.{}", child.id()));
        std::fs::write(&flag, "").unwrap();
        match signal {
            // SAFETY: signals the process this test spawned.
            Some(signal) => unsafe {
                libc::kill(i32::try_from(child.id()).unwrap(), signal);
            },
            None => std::fs::write(setup.work("release"), "").unwrap(),
        }
        child.wait().unwrap();
        assert!(!flag.exists(), "{signal:?}");
    }
}
