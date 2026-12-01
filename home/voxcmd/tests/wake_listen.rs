//! `voxcmd wake listen --pcm` on the committed clips and on audio built from them, and exit 78 without a model
//!
//! No microphone and no `wake.json`: `--pcm` reads a file. `cortana` is a synthetic voice saying the word, which triggers
//! at the default level with no setting. `silence_then_noise` scores at most 0.047 and triggers nothing.
use std::path::{Path, PathBuf};
use std::process::{Command, Output};

const FRAME_SAMPLES: usize = 1280;
/// The word triggers on frame 25 of its clip (0-based), through the burst rule: it is the second frame over 0.8.
const TRIGGER_FRAME: usize = 25;
const LEADING_SILENCE_SAMPLES: usize = 24000;

fn manifest(path: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join(path)
}

fn feature_dir() -> Option<PathBuf> {
    let data_home = std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(std::env::var_os("HOME").unwrap()).join(".local/share"));
    let dir = data_home.join("voxcmd-wake/models");
    (dir.join("melspectrogram.onnx").exists() && dir.join("embedding_model.onnx").exists()).then_some(dir)
}

struct Run {
    output: Output,
    runtime: tempfile::TempDir,
}

impl Run {
    fn lines(&self) -> Vec<String> {
        String::from_utf8_lossy(&self.output.stdout)
            .lines()
            .map(str::to_string)
            .collect()
    }

    fn triggers(&self) -> Vec<usize> {
        self.lines()
            .iter()
            .filter_map(|line| line.strip_prefix("trigger "))
            .map(|rest| rest.split(' ').next().unwrap().parse().unwrap())
            .collect()
    }
}

fn wake_listen(args: &[&str], env: &[(&str, &str)], model_dir: Option<&Path>) -> Run {
    let runtime = tempfile::tempdir().unwrap();
    let mut command = Command::new(env!("CARGO_BIN_EXE_voxcmd"));
    command.args(["wake", "listen"]).args(args);
    for (key, _) in std::env::vars() {
        if key.starts_with("VOXCMD_") {
            command.env_remove(key);
        }
    }
    command
        // The setup errors send a toast; dry run prints it to stderr instead of the owner's desktop.
        .env("VOXCMD_DRY_RUN", "1")
        .env("XDG_RUNTIME_DIR", runtime.path())
        .env("VOXCMD_VOICE_ENV_FILE", runtime.path().join("no-voice.env"))
        .envs(env.iter().copied());
    if let Some(dir) = model_dir {
        command.env("VOXCMD_WAKE_MODEL_DIR", dir);
    }
    Run {
        output: command.output().unwrap(),
        runtime,
    }
}

fn fixture(file: &str) -> PathBuf {
    manifest("tests/fixtures/wake").join(file)
}

fn word_samples() -> Vec<i16> {
    std::fs::read(fixture("cortana.s16"))
        .unwrap()
        .as_chunks::<2>()
        .0
        .iter()
        .map(|pair| i16::from_le_bytes(*pair))
        .collect()
}

fn write_pcm(dir: &Path, name: &str, samples: &[i16]) -> PathBuf {
    let path = dir.join(name);
    std::fs::write(
        &path,
        samples
            .iter()
            .flat_map(|sample| sample.to_le_bytes())
            .collect::<Vec<u8>>(),
    )
    .unwrap();
    path
}

/// The word clip through its trigger, silence, then the word again, with the two triggers `spacing` frames apart.
fn two_takes(dir: &Path, spacing: usize) -> PathBuf {
    let clip = word_samples();
    let first_take_end = (TRIGGER_FRAME + 1) * FRAME_SAMPLES;
    let second_word_start = spacing * FRAME_SAMPLES + LEADING_SILENCE_SAMPLES;
    let mut samples = clip[..first_take_end].to_vec();
    samples.resize(second_word_start, 0);
    samples.extend_from_slice(&clip[LEADING_SILENCE_SAMPLES..]);
    write_pcm(dir, "two_takes.s16", &samples)
}

/// Runs the clip at the default level and checks its exit, its score lines and that no `wake.json` appears.
fn listen_to_clip(name: &str, models: &Path) -> Run {
    let run = wake_listen(
        &["--pcm", fixture(&format!("{name}.s16")).to_str().unwrap()],
        &[],
        Some(models),
    );
    assert_eq!(
        run.output.status.code(),
        Some(0),
        "{}",
        String::from_utf8_lossy(&run.output.stderr)
    );
    let lines = run.lines();
    let score_lines: Vec<&String> = lines.iter().filter(|line| !line.starts_with("trigger ")).collect();
    let expected: Vec<f32> = std::fs::read_to_string(fixture(&format!("{name}.scores")))
        .unwrap()
        .lines()
        .map(|line| line.parse().unwrap())
        .collect();
    assert_eq!(score_lines.len(), expected.len(), "{lines:?}");
    for (index, (line, want)) in score_lines.iter().zip(&expected).enumerate() {
        let (frame, score) = line.split_once(' ').unwrap();
        assert_eq!(frame.parse::<usize>().unwrap(), index);
        // The line has 6 decimals.
        assert!(
            (score.parse::<f32>().unwrap() - want).abs() < 1e-3,
            "{line} against {want}"
        );
    }
    assert!(!run.runtime.path().join("voxcmd/wake.json").exists());
    run
}

#[test]
fn the_word_prints_one_score_line_per_frame_and_fires_once_at_the_default_level() {
    let Some(models) = feature_dir() else {
        return eprintln!("skipped: the feature models are not downloaded");
    };
    let run = listen_to_clip("cortana", &models);
    assert_eq!(run.triggers(), [TRIGGER_FRAME]);
    assert!(
        run.lines().iter().any(|line| line.starts_with("trigger 25 0.988")),
        "{:?}",
        run.lines()
    );
}

#[test]
fn the_noise_prints_one_score_line_per_frame_and_does_not_fire() {
    let Some(models) = feature_dir() else {
        return eprintln!("skipped: the feature models are not downloaded");
    };
    let run = listen_to_clip("silence_then_noise", &models);
    assert!(run.triggers().is_empty(), "the default level fired on noise");
}

#[test]
fn the_cooldown_swallows_a_second_take_inside_it_and_not_one_after_it() {
    let Some(models) = feature_dir() else {
        return eprintln!("skipped: the feature models are not downloaded");
    };
    let dir = tempfile::tempdir().unwrap();
    // 45 frames are 3.6 s, between the two cooldowns.
    let spacing = 45;
    let file = two_takes(dir.path(), spacing);
    let triggers_with = |cooldown: &str| {
        wake_listen(
            &["--pcm", file.to_str().unwrap()],
            &[("VOXCMD_WAKE_COOLDOWN_SECS", cooldown)],
            Some(&models),
        )
        .triggers()
    };
    assert_eq!(
        triggers_with("5"),
        [TRIGGER_FRAME],
        "a second take 3.6 s later, inside a 5 s cooldown"
    );
    assert_eq!(
        triggers_with("3"),
        [TRIGGER_FRAME, TRIGGER_FRAME + spacing],
        "after the default 3 s cooldown"
    );
}

#[test]
fn missing_models_and_a_bad_setting_exit_78() {
    let empty = tempfile::tempdir().unwrap();
    let run = wake_listen(&[], &[], Some(empty.path()));
    assert_eq!(run.output.status.code(), Some(78));
    assert!(
        String::from_utf8_lossy(&run.output.stderr).contains("melspectrogram.onnx is not in"),
        "{:?}",
        run.output
    );
    let pcm = write_pcm(empty.path(), "x.s16", &[0; FRAME_SAMPLES]);
    let run = wake_listen(&["--pcm", pcm.to_str().unwrap()], &[], Some(empty.path()));
    assert_eq!(run.output.status.code(), Some(78), "a --pcm run needs the models too");
    let run = wake_listen(&[], &[("VOXCMD_WAKE_SENSITIVITY", "loud")], Some(empty.path()));
    assert_eq!(run.output.status.code(), Some(78));
    assert!(String::from_utf8_lossy(&run.output.stderr).contains("VOXCMD_WAKE_SENSITIVITY must be"));
    let run = wake_listen(&[], &[("VOXCMD_WAKE_PAUSE_FOR_MIC", "yes")], Some(empty.path()));
    assert_eq!(run.output.status.code(), Some(78));
}

#[test]
fn check_says_what_is_missing_and_exits_1() {
    let empty = tempfile::tempdir().unwrap();
    let run = wake_listen(&["--check"], &[], Some(empty.path()));
    assert_eq!(run.output.status.code(), Some(1));
    assert!(String::from_utf8_lossy(&run.output.stdout).contains("melspectrogram.onnx is not in"));
    if let Some(models) = feature_dir() {
        assert_eq!(
            wake_listen(&["--check"], &[], Some(&models)).output.status.code(),
            Some(0)
        );
    }
}

#[test]
fn a_missing_pcm_file_fails_with_exit_1() {
    let Some(models) = feature_dir() else {
        return eprintln!("skipped: the feature models are not downloaded");
    };
    let run = wake_listen(&["--pcm", "/nonexistent/take.s16"], &[], Some(&models));
    assert_eq!(run.output.status.code(), Some(1));
}
