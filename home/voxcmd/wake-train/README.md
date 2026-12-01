# Wake model recipe

Trains the "cortana" wake head that voxcmd tracks as `../.local/share/voxcmd/cortana.onnx`. It uses only synthetic
speech (three TTS engines) and public audio. Nobody records anything. The recipe makes `cortana_synth2.onnx`, the
head the repo ships after issue 1696. Stow ignores this folder, so it never reaches `$HOME`.

## What you need

- An NVIDIA GPU with 8 GB. The recipe was run on a 25 W RTX 4070 laptop GPU. The recipe takes about 2 h after the
  downloads, mostly TTS and rendering.
- About 30 GB of disk: 19.5 GB of downloads in `$TRAIN_ROOT/data`, 3 GB of voices and test audio and about 4 GB of
  generated clips in `$WORK_DIR`.
- A Python 3.10 (`PYTHON310`, default `python3.10`), `wget`, `curl`, `git` and `sha256sum`. Python 3.11 or newer runs `make_phrases.py`.
- Network access for the downloads. Most sources are pinned, the AMI recordings are not (see [MANIFEST.md](MANIFEST.md)).

`TRAIN_ROOT` (default `~/.cache/voxcmd-wake-train`) holds `venv/`, `src/` and `data/`. `WORK_DIR` (default
`$TRAIN_ROOT/work`) holds the generated files. Both stay outside the repo. Nothing here touches the live desktop.

## Run it

```bash
cd home/voxcmd/wake-train
# make_phrases.py needs Python 3.11 (tomllib), so run it with the system python3 before env.sh puts the 3.10 venv first
T=${TRAIN_ROOT:-$HOME/.cache/voxcmd-wake-train}; mkdir -p "$T/data"
python3 -I make_phrases.py ../.config/voxcmd/integrations "$T/data/command_phrases.txt"
bash setup_env.sh                  # venv from requirements.lock.txt, the two pinned source repos, the v0.5.1 feature models
bash fetch_data.sh                 # about 19.5 GB, resumable, sha256 checked
bash run.sh                        # downloads voices, makes the pools, renders, trains c1 then c3_drop0.2
```

The phrase list depends on the integrations in the checkout. The original run read 108 phrases, and a public checkout
gives 104, because the original machine also had a local integration that is not in the repo. Every run-in text differs
as a result, so a rerun makes an equivalent model and not the same bytes.

`run.sh` is the order of every step and ends at `$WORK_DIR/models/c3_drop0.2.onnx`. `pick.py` prints the operating
point from public false-wake audio (SEL) and held-out synthetic voices. It never reads a real recording. The shipped
point is threshold 0.8 with 3 frames.

`check_model_shape.py <new.onnx>` confirms the head is a drop-in for the tracked one (input [1,16,96], same ops and
weight shapes), so the Rust side needs no change. The new file still needs its sha256 pin in
`src/voice/wake/models.rs` and regenerated goldens.

## Check a model against real takes

`score_candidate.py <model.onnx> <threshold> <rule A|B>` scores raw 16 kHz mono `.s16` takes through a port of the
decider (`sweep.py`) and prints false wakes per hour on the public TEST audio. Point `TAKES_DIR` at the folder
(default `$TRAIN_ROOT/takes`). Files named `cortana-*` count as plain and `runin-*` as run-in. The takes stay out of
git and out of training. The script appends one line to `$WORK_DIR/looks.jsonl` per look, so a look at a threshold
chosen beforehand stays honest. Run it once per model.

`finalrates.py` prints false wakes per hour on TEST and SEL for the old head and the new one. `OLD_ONNX` must name the
old head (below), because `cortana.onnx` in the repo is the new head once it is swapped in.
`render_specific.py` then `spec_eval.py shipped@0.8@A <model.onnx>@0.8@A` (`shipped` means `OLD_ONNX`) gives the share of mic-like utterances
that fire without the wake word. `BASELINE_ONNX` names the stock-recipe head for extra comparison rows and may stay unset.

The old head is the blob that commit b7572fcba tracked: `git show b7572fcba:home/voxcmd/.local/share/voxcmd/cortana.onnx > old.onnx`.
Export `OLD_ONNX=$PWD/old.onnx`. Unset, it falls back to the tracked file, which is only right before the swap.

## Result

`c3_drop0.2` at 0.8 and 3 frames: 20 of 20 plain and 9 of 9 run-in takes, 0.31 false wakes per hour on 19.2 h of
public audio no training saw, with the frames-only rule (rule A of `sweep.py`). The head before it, same rule: 10 of 20,
0 of 9, 4.78 per hour. With the live decider's burst rule added (rule B) the new head gives 0.68 per hour, and the old
one 13 of 20 and 13.15 per hour. Near words from the evaluation set (two voices) fire on 20 to 29 percent of utterances against 2.5 to 13.5 for the old
head, both rule A. 5 of its 10 spoken words (Fontana, Santana, Quintana, curtains, courtyard) and 1 of its 25 phoneme
strings also appear in the training near-word texts, so the rate is probably understated for words no training text
held (for example "bor-TAH-na", "kor-TAH-ra"). In the live path Whisper
confirms each fire, and it accepts about half of the near-word fires. On 1600 near-word clips (synthetic voices) the
fires it accepts, each of which starts a recording, are 12.2% of the clips at strict with the frames-only rule and 13.8%
with the burst rule, against 3.6% and 4.6% for the old head. The rates above this come from a Python port of the decider.
The model has also run on tract through the real Rust scorer and decider, with the same result on the takes (20 and 9).
In one live trial by one speaker it was better than the old head by feel, and "cortado" and "katana" woke it every time.

## Licenses

[MANIFEST.md](MANIFEST.md) lists every source with its license and pinned revision. Two notes:

- Kokoro-82M is Apache-2.0, but its model card says its training set includes synthetic audio from closed TTS
  vendors. The owner accepted this. No matched run without Kokoro exists, so its effect is unmeasured: an earlier,
  smaller model without it scored 0.706 on the development set, against 0.834 for the final one (see the manifest).
- The ACAV100M negative features are CC BY-NC-SA 4.0, as are openWakeWord's own released models. The head before
  this recipe was not documented, and openWakeWord's own training uses these features.

## Files

The recipe, in the order `run.sh` runs it.

| File | What |
| --- | --- |
| `setup_env.sh`, `env.sh`, `requirements.lock.txt` | The venv (exact versions), the pinned source repos, the environment every script sources. |
| `fetch_data.sh`, `prep_background.py` | The training data (pinned) and the AudioSet shards turned into background wavs. |
| `make_phrases.py` | The command phrases from the integrations, the text of the run-in positives. |
| `dl.sh`, `dl_ami.sh` | Kokoro, Piper voices, LibriSpeech and AMI (pinned). |
| `gen_all.sh`, `gen_tts.py`, `near_words.py` | The TTS pools: "cortana" alone and run into a command, near-word negatives. |
| `neg_feats.py` | Embeddings of the public false-wake audio, split into SEL and TEST. |
| `lib.py`, `render.py`, `render_dev.py`, `render_train.py` | Live-parity features (per-chunk mel), noise-suppression simulation, the dev and training renders. |
| `train2.py`, `mine.py` | Training (EMA, dropout, labels 0 to 0.64 s after the word) and the hard-negative mining pass. |
| `evalx.py`, `sweep.py`, `pick.py` | The decider port, scoring, and the operating-point pick. |
| `score_candidate.py`, `score_takes.py`, `finalrates.py`, `render_specific.py`, `spec_eval.py`, `check_model_shape.py` | Evaluation behind the numbers above. |

Left out on purpose:

- `runs1.sh` to `runs6.sh` and `wait.sh`: the ablation grid and seed runs (experiments, not inputs to the shipped model). `run.sh` holds the two trainings the shipped head needs.
- `diag/*`: one-off diagnostics of why the stock-recipe head failed. They need that head and the owner's takes.
- The stock-recipe path (`gen_clips.py`, `make_features.py`, `train_head.py`, its configs, `decider-sweep` main):
  it made the baseline that this recipe replaced, and the new recipe does not read it. Only its `export_onnx` was
  needed, and it now sits in `train2.py`.
- `looks.jsonl`, logs, models, features and takes: data, not recipe.

A rerun does not reproduce the bytes or the exact numbers. Training is nondeterministic (loader threads seeded by
thread id, queue order, CUDA), the phrase list differs (above), and the dev pool files were replaced once between two
renders of the original run. `run.sh` ends at `models/c3_drop0.2.onnx`. The original `models/c3_drop0.2.onnx`
carries `model.`-prefixed weight names. The shipped `cortana_synth2.onnx` has the same weights (equal arrays, same ops)
under plain names, made by a rename that no tracked script holds. The tracked `train2.py` writes plain names, which is
what `check_model_shape.py` compares, so a rerun passes that check without the rename.

## Code

Start at `run.sh`. `lib.py` holds the paths, the stream features and the head scorer every script shares. `render.py`
holds the training-audio simulation, the part that took the most trial and error: change it only with a reason
measured on real mic audio.
