#!/usr/bin/env bash
# The whole recipe in order, from nothing to cortana_synth2.onnx. About 2 h on a 25 W RTX 4070 (mostly TTS and
# rendering) after the setup and downloads, which take longer. Licenses: MANIFEST.md. Dev and test audio is never trained on.
# Run `setup_env.sh`, `fetch_data.sh` and `python3 -I make_phrases.py <integrations dir> $TRAIN_ROOT/data/command_phrases.txt`
# once first (README.md, "Run it").
set -e
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
mkdir -p "$WORK_DIR/models" "$WORK_DIR/logs"
cd "$WORK_DIR"
bash "$here/dl.sh"
bash "$here/dl_ami.sh"
bash "$here/gen_all.sh"     # the 40000-clip libritts run hit GPU memory, so 30000
python "$here/neg_feats.py" # SEL and TEST public negatives
python "$here/render_dev.py"
python "$here/render_train.py" gen/feat_piper.npz 3 11 gen/piper_*_train.npz
python "$here/render_train.py" gen/feat_lib.npz 2 12 gen/libritts_train.npz
python "$here/render_train.py" gen/feat_kok.npz 5 13 gen/kokoro_train.npz
python "$here/train2.py" c1 feat=lib,piper,kok steps=30000 neg_w=20
python "$here/mine.py" models/c1.onnx gen/hard_c1.npz 60000
python "$here/train2.py" c3_drop0.2 feat=lib,piper,kok steps=30000 neg_w=20 drop=.2 noise=1 hardfile=hard_c1.npz
python "$here/pick.py" models/c3_drop0.2.onnx              # threshold from SEL (and dev), never from the takes
python "$here/check_model_shape.py" models/c3_drop0.2.onnx # same graph shape as the tracked cortana.onnx
# Evaluation that backs the reported numbers, each run once at a point fixed beforehand:
#   TAKES_DIR=<takes> python "$here/score_candidate.py" models/c3_drop0.2.onnx 0.8 A   # the owner's 29 takes, then TEST false wakes
#   python "$here/finalrates.py"                                                       # TEST and SEL false wakes per hour
#   python "$here/render_specific.py"; python "$here/spec_eval.py" shipped@0.8@A models/c3_drop0.2.onnx@0.8@A
