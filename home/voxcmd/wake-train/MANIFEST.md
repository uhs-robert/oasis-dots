# Data, voices and tools

Everything public. No recording of the owner is in this folder or used for training. Sizes are on disk.
`fetch_data.sh`, `dl.sh` and `dl_ami.sh` repeat the downloads. Pinning differs by source:

- sha256 checked: the ACAV features, the validation set, the libritts generator, the two LibriSpeech archives.
- Pinned to a Hugging Face commit, no sha256 checked: Kokoro (model and voices), the Piper voices, AudioSet shards, the MIT RIRs. A commit fixes the content, and the original run used `resolve/main`, so the commit is the one current on 2026-11-30. The sha256 of Kokoro's `model.onnx` and two Piper voices matched that commit's file list.
- The two feature models (v0.5.1) are checked against the sha256 in `src/voice/wake/models.rs` by `setup_env.sh`.
- Not pinned: the 20 AMI recordings (the mirror has no revision) and the two source repos' history beyond their pinned commits.

The Piper cards were read in the copy `dl.sh` saves (pinned commit), also on 2026-11-30. How each license was learned: "read" means I read the card or README at the URL on 2026-11-30. "carried over" means it comes from the earlier manifest of this work and was not read again.

## Training data and tools (`fetch_data.sh`, `setup_env.sh`)

| What | Source (pinned) | License | Size | Used for |
| --- | --- | --- | --- | --- |
| openwakeword_features_ACAV100M_2000_hrs_16bit.npy | huggingface.co/datasets/davidscripka/openwakeword_features @ 985bf1b4 | CC BY-NC-SA 4.0 (read: huggingface.co/datasets/davidscripka/openwakeword_features, front matter) | 17.3 GB | negative features, about 2000 h of [16,96] rows |
| validation_set_features.npy | same dataset | same | 185 MB | public false-wake audio, about 11 h; half of it SEL, half TEST |
| MIT room impulse responses (270 wavs, 16 kHz) | huggingface.co/datasets/davidscripka/MIT_environmental_impulse_responses @ b824a1ef | none stated (read: card front matter says `license: unknown`, huggingface.co/datasets/davidscripka/MIT_environmental_impulse_responses) | 8.4 MB | reverberation |
| AudioSet bal_train 02 and 09 (1000 clips, converted to 16 kHz wav) | huggingface.co/datasets/agkphysics/AudioSet @ 0c609e83 | CC BY 4.0 (read: huggingface.co/datasets/agkphysics/AudioSet, Licensing Information) | 1.4 GB parquet, 306 MB wav | background noise |
| en_US-libritts_r-medium.pt (Piper multi-speaker generator) | github.com/rhasspy/piper-sample-generator release v2.0.0 | CC BY 4.0 (carried over, LibriTTS-R, the corpus it was trained on) | 195 MB | TTS train and dev |
| melspectrogram.onnx, embedding_model.onnx | github.com/dscripka/openWakeWord release v0.5.1 | code Apache-2.0, released models CC BY-NC-SA 4.0 (read: openWakeWord README, License section, at the pinned commit) | 2 MB | feature models, sha256 equal to the pins in src/voice/wake/models.rs |

The ACAV100M features are CC BY-NC-SA 4.0. A head trained on them carries that share-alike and non-commercial
term, as openWakeWord's own released models do. The head before this recipe was not documented, and openWakeWord's own
training uses these features.

Source repos, cloned into `$TRAIN_ROOT/src`: dscripka/openWakeWord at 368c03716d1e92591906a84949bc477f3a834455 (package
0.6.0) and rhasspy/piper-sample-generator at 2971426a55072f7d22fec416ca7800df8bd23207 (package 3.2.0).

sha256 of the large files:

- ACAV100M features 721a66d0682c65a1b5c1da0aa109409cede1d20e28b15235c344b000cbb7654f
- validation set a56a8a0f8e0efb91900acc6de4c0cdf4c564842e8475a7d49b36c039e17a690f
- libritts generator e95ee53770bf598c354a6e6dbfc95ccb259aeeb501d35a86be8a767429ab0ff6

## Voices and evaluation audio (`dl.sh`, `dl_ami.sh`)

| What | Source (pinned) | License | Used for |
| --- | --- | --- | --- |
| Kokoro-82M v1.0 (onnx timestamped export) | huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX-timestamped @ dd4401a9 | Apache-2.0 (read: huggingface.co/hexgrad/Kokoro-82M, the base model's card, and the onnx export's front matter) | TTS train (28 voices and blends), dev (13 other voices) |
| Piper en_GB-aru | huggingface.co/rhasspy/piper-voices @ a2a2ad27 || CC BY 4.0 (read: the voice's MODEL_CARD, which `dl.sh` saves) | TTS train |
| Piper en_US-kristin, en_US-john, en_US-ljspeech | same || public domain (read: the voice's MODEL_CARD, which `dl.sh` saves) | TTS train |
| Piper en_GB-cori, en_GB-alba | same || CC BY 4.0 (read: the voice's MODEL_CARD, which `dl.sh` saves) | TTS train |
| Piper en_GB-vctk | same || CC BY 4.0 (read: the voice's MODEL_CARD, which `dl.sh` saves) | dev only |
| Piper en_US-joe, en_US-sam, en_US-norman | same || CC0, Apache-2.0, public domain (read: the voice's MODEL_CARD, which `dl.sh` saves) | dev only |
| LibriSpeech dev-clean and test-clean | openslr.org/12 (sha256 in dl.sh) | CC BY 4.0 (carried over) | false-wake SEL and TEST |
| AMI meetings, Array1-01 (far field), 20 meetings | groups.inf.ed.ac.uk/ami (not pinned) | CC BY 4.0 (carried over) | false-wake SEL and TEST |

SEL picks thresholds and the recipe. TEST is read only for the final rates. Dev and test audio is never trained on.

Skipped for license: lessac, hfc, ryan, semaine, l2arctic, southern and northern English (share-alike), arctic (part
without a license).

Kokoro's model card says its training set includes synthetic audio from closed TTS vendors. The weights are Apache-2.0.
The owner accepted this for the shipped model. No matched run without Kokoro exists. An earlier, smaller model without
it (libritts and Piper, 15 k steps, dropout .1, no mined negatives) scored 0.706 on the development set, against
0.834 for the final model (30 k steps, dropout .2, mined negatives). The gap is not the effect of Kokoro alone.
