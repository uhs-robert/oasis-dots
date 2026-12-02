//! the audio of a possible run-in ("Cortana open firefox" in one breath): what the ring held at the trigger and every
//! frame since, whether speech follows the wake word, and where it ends
//!
//! The pause is auto-stop's: its detector (`SpeechThenSilence`) and its settings, with a threshold fixed at the
//! trigger. Auto-stop follows the room from a quiet start, and here the audio starts in mid-speech.
//!
//! The decision is on energy alone, so it is wrong at times. Speech taken for quiet loses the words, as a wake word
//! always did. Quiet taken for speech (music as loud as the voice) costs a capture that ends with the wake word alone,
//! and the voxtype recording starts after it.
use crate::voice::autostop::detector::{self, FRAME_SECS, SpeechThenSilence, Verdict, frame_level_db};
use crate::voice::autostop::settings::Settings;
use crate::voice::capture::{SAMPLE_RATE, wav_bytes};

/// Audio kept after the trigger, at most: what bounds the memory and ends a capture that never pauses.
pub const CAP_SECS: usize = 15;
// Measured on 559 synthetic clips, "Cortana" alone and run into a command, at 0.64 s after the trigger (a confirmation
// of 0.4 s). With these values 89% of the run-ins count as speech (69% with loud noise and reverb), and 6% of the lone
// words (10%).
/// How long after the trigger the wake word itself may still sound.
const WORD_TAIL_SECS: f64 = 0.24;
/// Speech is at most this far under the loudest part of the wake word: the same voice goes on, and music or a fan in
/// the background is mostly further down.
const BELOW_WORD_MOST_DB: f64 = 15.0;
/// And it need not be nearer to it than this, however loud the room is taken for. Before a word said in the middle of
/// talk, or with a microphone that gives digital silence, the detector takes the talk itself for the room.
const BELOW_WORD_LEAST_DB: f64 = 6.0;
/// No voice is quieter.
const QUIETEST_DB: f64 = -70.0;
/// The wake word lies within this much audio before the trigger.
const WORD_SECS: f64 = 0.8;

pub struct Utterance {
    samples: Vec<i16>,
    samples_at_trigger: usize,
    samples_scored: usize,
    detector: SpeechThenSilence,
    has_speech: bool,
    is_complete: bool,
}

impl Utterance {
    /// `ring` is the audio up to the trigger, oldest first. An error is a bad auto-stop setting.
    pub fn new<'a>(ring: impl IntoIterator<Item = &'a Vec<i16>>, settings: Settings) -> Result<Self, String> {
        let samples: Vec<i16> = ring.into_iter().flatten().copied().collect();
        let threshold_db = speech_threshold_db(&samples, &settings)?;
        let settings = settings
            .with("threshold_db", threshold_db.to_string())
            // The wake word is speech enough.
            .with("min_speech_secs", "0".to_string())
            .with("max_secs", "0".to_string())
            .with("threshold_file", String::new());
        let mut utterance = Self {
            samples_at_trigger: samples.len(),
            samples,
            samples_scored: 0,
            detector: silent_detector(&settings)?,
            has_speech: false,
            is_complete: false,
        };
        utterance.score();
        Ok(utterance)
    }

    pub fn push(&mut self, frame: &[i16]) {
        if self.is_complete {
            return;
        }
        self.samples.extend_from_slice(frame);
        self.score();
        if self.samples.len() - self.samples_at_trigger >= CAP_SECS * SAMPLE_RATE as usize {
            self.is_complete = true;
        }
    }

    /// Speech goes on after the wake word's own end.
    pub fn has_speech(&self) -> bool {
        self.has_speech
    }

    /// The pause after that speech has come, or the cap. Nothing is added from then on.
    pub fn is_complete(&self) -> bool {
        self.is_complete
    }

    pub fn secs(&self) -> f64 {
        self.samples.len() as f64 / f64::from(SAMPLE_RATE)
    }

    pub fn into_wav(self) -> Vec<u8> {
        wav_bytes([&self.samples])
    }

    fn score(&mut self) {
        let trigger_secs = self.samples_at_trigger as f64 / f64::from(SAMPLE_RATE);
        while let Some(frame) = self
            .samples
            .get(self.samples_scored..self.samples_scored + detector::FRAME_SAMPLES)
        {
            let verdict = self.detector.feed(frame);
            self.samples_scored += detector::FRAME_SAMPLES;
            let in_speech = self.detector.quiet_secs == 0.0;
            if in_speech && self.detector.elapsed_secs - trigger_secs > WORD_TAIL_SECS {
                self.has_speech = true;
            }
            // A pause before any speech is the gap after the word, while a slow confirmation runs.
            if self.has_speech && verdict == Some(Verdict::Silence) {
                self.is_complete = true;
                return;
            }
        }
    }
}

/// Louder than the room before the trigger by auto-stop's margin, as far as the level of the wake word allows.
fn speech_threshold_db(ring: &[i16], settings: &Settings) -> Result<f64, String> {
    let mut room = silent_detector(settings)?;
    let frames = ring.as_chunks::<{ detector::FRAME_SAMPLES }>().0;
    for frame in frames {
        room.feed(frame);
    }
    let word_frames = (WORD_SECS / FRAME_SECS) as usize;
    let word_db = frames
        .iter()
        .rev()
        .take(word_frames)
        .map(|frame| frame_level_db(frame))
        .fold(f64::NEG_INFINITY, f64::max);
    let near_the_word = room
        .threshold_db()
        .min(word_db - BELOW_WORD_LEAST_DB)
        .max(word_db - BELOW_WORD_MOST_DB);
    Ok(near_the_word.max(QUIETEST_DB))
}

fn silent_detector(settings: &Settings) -> Result<SpeechThenSilence, String> {
    SpeechThenSilence::new(settings, Box::new(|_| {}), Box::new(|_| {}))
}

#[cfg(test)]
pub mod tests {
    use super::*;

    const FRAME_SAMPLES: usize = 1280;
    const RING_FRAMES: usize = 25;

    pub fn settings() -> Settings {
        Settings::from_test_env(Vec::new())
    }

    fn samples_for(secs: f64) -> usize {
        (secs * f64::from(SAMPLE_RATE)) as usize
    }

    fn amplitude(db: f64) -> f64 {
        32768.0 * 10f64.powf(db / 20.0)
    }

    /// Steady noise of this level (a fan, a room).
    fn noise(secs: f64, db: f64) -> Vec<i16> {
        let mut state = 0x2545_f491_4f6c_dd1d_u64;
        (0..samples_for(secs))
            .map(|_| {
                state ^= state << 13;
                state ^= state >> 7;
                state ^= state << 17;
                let uniform = (state >> 11) as f64 / (1u64 << 53) as f64 * 2.0 - 1.0;
                (uniform * amplitude(db) * 3f64.sqrt()) as i16
            })
            .collect()
    }

    /// A syllable-paced tone of this level.
    fn voice(secs: f64, db: f64) -> Vec<i16> {
        tone(secs, db, 4.0, 1.0)
    }

    /// Never quiet, the level swinging with each beat by `swing` of itself.
    fn music(secs: f64, db: f64) -> Vec<i16> {
        tone(secs, db, 2.0, 0.6)
    }

    fn tone(secs: f64, db: f64, beats: f64, swing: f64) -> Vec<i16> {
        let rate = f64::from(SAMPLE_RATE);
        (0..samples_for(secs))
            .map(|i| {
                let at = i as f64 / rate;
                let envelope = 1.0 - swing + swing * (std::f64::consts::PI * beats * at).sin().abs();
                let wave = (2.0 * std::f64::consts::PI * 180.0 * at).sin();
                (amplitude(db) * 2f64.sqrt() * envelope * wave) as i16
            })
            .collect()
    }

    fn mix(one: &[i16], other: &[i16]) -> Vec<i16> {
        one.iter().zip(other).map(|(a, b)| a.saturating_add(*b)).collect()
    }

    fn joined(parts: &[Vec<i16>]) -> Vec<i16> {
        parts.concat()
    }

    /// The utterance after `before`, whose end is the trigger, and `since`.
    fn heard(before: &[i16], since: &[i16]) -> Utterance {
        let ring: Vec<Vec<i16>> = before.chunks(FRAME_SAMPLES).map(<[i16]>::to_vec).collect();
        let kept = ring.len().saturating_sub(RING_FRAMES);
        let mut utterance = Utterance::new(&ring[kept..], settings()).unwrap();
        for frame in since.chunks(FRAME_SAMPLES) {
            utterance.push(frame);
        }
        utterance
    }

    /// The word at -18 dBFS in this room.
    fn word_in(room_db: f64) -> Vec<i16> {
        mix(
            &joined(&[vec![0; samples_for(1.4)], voice(0.6, -18.0)]),
            &noise(2.0, room_db),
        )
    }

    /// 0.64 s after the trigger, where a confirmation of 0.4 s is in.
    const AT_VERDICT: f64 = 0.64;

    #[test]
    fn a_lone_word_is_quiet_in_silence_and_in_a_noisy_room() {
        for room_db in [-90.0, -60.0, -45.0, -38.0, -30.0] {
            let utterance = heard(&word_in(room_db), &noise(4.0, room_db));
            assert!(!utterance.has_speech(), "room {room_db}");
            assert!(
                !utterance.is_complete(),
                "room {room_db}: a pause before speech ended it"
            );
        }
        let digital = heard(&vec![0; samples_for(2.0)], &vec![0; samples_for(4.0)]);
        assert!(!digital.has_speech());
    }

    #[test]
    fn a_word_run_into_a_command_is_speech_at_the_verdict() {
        for (room_db, voice_db) in [(-100.0, -18.0), (-60.0, -18.0), (-45.0, -22.0), (-38.0, -18.0)] {
            let since = mix(&voice(AT_VERDICT, voice_db), &noise(AT_VERDICT, room_db));
            assert!(
                heard(&word_in(room_db), &since).has_speech(),
                "room {room_db}, voice {voice_db}"
            );
        }
    }

    #[test]
    fn a_word_said_in_the_middle_of_talk_and_run_into_a_command_is_speech() {
        let before = voice(2.0, -18.0);
        assert!(heard(&before, &voice(AT_VERDICT, -18.0)).has_speech());
        assert!(!heard(&before, &noise(4.0, -50.0)).has_speech());
    }

    #[test]
    fn with_a_microphone_that_gives_digital_silence_the_word_is_not_taken_for_the_room() {
        let before = joined(&[vec![0; samples_for(1.4)], noise(0.6, -18.0)]);
        assert!(heard(&before, &noise(AT_VERDICT, -18.0)).has_speech());
        assert!(!heard(&before, &vec![0; samples_for(4.0)]).has_speech());
    }

    #[test]
    fn the_end_of_the_word_after_an_early_trigger_is_not_speech() {
        for tail_secs in [0.08, 0.16, 0.2] {
            let since = joined(&[noise(tail_secs, -18.0), noise(1.0, -60.0)]);
            assert!(!heard(&word_in(-60.0), &since).has_speech(), "tail {tail_secs}");
        }
        let longer = joined(&[noise(0.4, -18.0), noise(1.0, -60.0)]);
        assert!(heard(&word_in(-60.0), &longer).has_speech());
    }

    #[test]
    fn a_click_after_the_word_is_not_speech() {
        let since = joined(&[noise(0.4, -60.0), noise(0.05, -12.0), noise(1.0, -60.0)]);
        assert!(!heard(&word_in(-60.0), &since).has_speech());
    }

    #[test]
    fn music_under_the_voice_is_not_speech_and_does_not_hold_off_the_pause() {
        let before = mix(&word_in(-60.0), &music(2.0, -38.0));
        assert!(!heard(&before, &music(4.0, -38.0)).has_speech());
        let since = joined(&[mix(&voice(1.0, -18.0), &music(1.0, -38.0)), music(3.0, -38.0)]);
        let utterance = heard(&before, &since);
        assert!(utterance.has_speech() && utterance.is_complete());
        assert!((3.9..4.4).contains(&utterance.secs()), "{}", utterance.secs());
    }

    #[test]
    fn music_with_gaps_is_told_by_the_level_of_the_word() {
        let gapped = |secs| tone(secs, -36.0, 2.0, 1.0);
        let before = mix(&word_in(-60.0), &gapped(2.0));
        assert!(!heard(&before, &gapped(4.0)).has_speech());
    }

    #[test]
    fn music_as_loud_as_the_voice_ends_at_the_cap() {
        let before = mix(&word_in(-60.0), &music(2.0, -20.0));
        let utterance = heard(&before, &music(20.0, -20.0));
        assert!(utterance.is_complete());
        assert!((utterance.secs() - 17.0).abs() < 0.1, "{}", utterance.secs());
    }

    #[test]
    fn clipped_speech_is_speech_and_its_pause_ends_it() {
        let clip = |samples: Vec<i16>| -> Vec<i16> {
            samples
                .iter()
                .map(|sample| sample.saturating_mul(8).clamp(-32000, 32000))
                .collect()
        };
        let before = joined(&[noise(1.4, -60.0), clip(voice(0.6, -10.0))]);
        let since = joined(&[clip(voice(1.0, -10.0)), noise(2.0, -60.0)]);
        let utterance = heard(&before, &since);
        assert!(utterance.has_speech() && utterance.is_complete());
        assert!(!heard(&before, &noise(3.0, -60.0)).has_speech());
    }

    #[test]
    fn the_pause_is_a_second_and_a_shorter_one_does_not_end_it() {
        let before = word_in(-60.0);
        let gap = joined(&[voice(0.8, -18.0), noise(0.85, -60.0), voice(0.8, -18.0)]);
        assert!(!heard(&before, &gap).is_complete());
        let ended = heard(&before, &joined(&[gap, noise(3.0, -60.0)]));
        assert!(ended.is_complete());
        assert!((5.3..5.8).contains(&ended.secs()), "{}", ended.secs());
    }

    #[test]
    fn a_command_after_a_long_gap_ends_at_its_own_pause() {
        // A slow confirmation: the second of quiet after the word is already over when the command starts.
        let since = joined(&[noise(1.6, -60.0), voice(0.8, -18.0), noise(2.0, -60.0)]);
        let utterance = heard(&word_in(-60.0), &since);
        assert!(utterance.has_speech() && utterance.is_complete());
        assert!(utterance.secs() > 2.0 + 1.6 + 0.8 + 0.9, "{}", utterance.secs());
    }

    #[test]
    fn the_pause_is_auto_stop_s_setting() {
        let settings = || Settings::from_test_env(vec![("VOXCMD_AUTOSTOP_SILENCE_SECS".into(), "2".into())]);
        let ring: Vec<Vec<i16>> = word_in(-60.0).chunks(FRAME_SAMPLES).map(<[i16]>::to_vec).collect();
        let mut utterance = Utterance::new(&ring, settings()).unwrap();
        for frame in joined(&[voice(0.8, -18.0), noise(1.5, -60.0)]).chunks(FRAME_SAMPLES) {
            utterance.push(frame);
        }
        assert!(!utterance.is_complete());
        for frame in noise(1.0, -60.0).chunks(FRAME_SAMPLES) {
            utterance.push(frame);
        }
        assert!(utterance.is_complete());
        let bad = Settings::from_test_env(vec![("VOXCMD_AUTOSTOP_SILENCE_SECS".into(), "soon".into())]);
        assert!(Utterance::new(&ring, bad).is_err());
    }

    #[test]
    fn it_never_holds_more_than_the_ring_and_the_cap() {
        for level_db in [-90.0, -18.0] {
            let mut utterance = heard(&word_in(-60.0), &noise(60.0, level_db));
            assert!(utterance.is_complete());
            let most = samples_for(2.0) + CAP_SECS * SAMPLE_RATE as usize + FRAME_SAMPLES;
            assert!(utterance.samples.len() <= most, "{level_db}");
            let len = utterance.samples.len();
            utterance.push(&[1; FRAME_SAMPLES]);
            assert_eq!(utterance.samples.len(), len);
        }
    }

    #[test]
    fn the_wav_holds_every_sample_in_order() {
        let before: Vec<i16> = (0..samples_for(2.0)).map(|i| (i % 7919) as i16).collect();
        let since: Vec<i16> = (0..samples_for(1.6)).map(|i| -((i % 6007) as i16)).collect();
        let wav = heard(&before, &since).into_wav();
        let want: Vec<u8> = before
            .iter()
            .chain(&since)
            .flat_map(|sample| sample.to_le_bytes())
            .collect();
        assert_eq!(wav[44..], want);
    }

    /// The committed clip of the word triggers at this frame (`tests/wake_listen.rs`).
    const CLIP_TRIGGER_FRAME: usize = 25;

    #[test]
    fn the_committed_clip_is_a_lone_word_and_speech_after_it_a_run_in() {
        let clip: Vec<i16> = include_bytes!("../../../tests/fixtures/wake/cortana.s16")
            .as_chunks::<2>()
            .0
            .iter()
            .map(|pair| i16::from_le_bytes(*pair))
            .collect();
        let (before, since) = clip.split_at((CLIP_TRIGGER_FRAME + 1) * FRAME_SAMPLES);
        assert!(!heard(before, since).has_speech());
        // The word itself again, as the speech that follows.
        let word = &clip[samples_for(1.5)..samples_for(2.1)];
        let run_in = heard(before, &joined(&[word.to_vec(), vec![0; samples_for(1.5)]]));
        assert!(run_in.has_speech() && run_in.is_complete());
    }
}
