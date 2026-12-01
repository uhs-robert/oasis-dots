#!/usr/bin/env bash
# Builds the isolated environment in $TRAIN_ROOT (default ~/.cache/voxcmd-wake-train). Touches no system package and not
# the system python: the venv is made from a separate python 3.10, named by $PYTHON310 (default: python3.10 on PATH;
# `uv python install 3.10` gives one).
# requirements.lock.txt is the exact set the recipe was run with; torch is the CUDA 12.6 wheel (the driver runs CUDA 13,
# which loads CUDA 12 wheels fine).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
TRAIN_ROOT="${TRAIN_ROOT:-$HOME/.cache/voxcmd-wake-train}"
mkdir -p "$TRAIN_ROOT/src"
"${PYTHON310:-python3.10}" -m venv "$TRAIN_ROOT/venv"
pip="$TRAIN_ROOT/venv/bin/pip"
"$pip" install -q -U pip wheel setuptools
"$pip" install -q torch==2.14.1 torchaudio==2.11.0 --index-url https://download.pytorch.org/whl/cu126
# --no-deps: the lock and the two installs above hold every dependency but piper-tts's onnxruntime. That is the CPU
# build, which must not sit beside onnxruntime-gpu.
# The filter is anchored: torch-audiomentations, torch_pitch_shift, torchinfo and torchmetrics stay in the install.
grep -v -E '^(torch|torchaudio|triton)==|^nvidia-' "$here/requirements.lock.txt" | "$pip" install -q --no-deps -r /dev/stdin

cd "$TRAIN_ROOT/src"
[ -d openWakeWord ] || git clone -q https://github.com/dscripka/openWakeWord.git
[ -d piper-sample-generator ] || git clone -q https://github.com/rhasspy/piper-sample-generator.git
git -C openWakeWord checkout -q 368c03716d1e92591906a84949bc477f3a834455
git -C piper-sample-generator checkout -q 2971426a55072f7d22fec416ca7800df8bd23207
# --no-deps: both packages pin old versions of libraries the lock file already holds in newer, working versions.
"$pip" install -q --no-deps -e openWakeWord -e piper-sample-generator

# The v0.5.1 feature models go where openwakeword looks for them. The sha256 must equal src/voice/wake/models.rs.
models="$TRAIN_ROOT/src/openWakeWord/openwakeword/resources/models"
mkdir -p "$models"
for name in melspectrogram embedding_model; do
  wget -q -O "$models/$name.onnx" "https://github.com/dscripka/openWakeWord/releases/download/v0.5.1/$name.onnx"
done
cd "$models"
echo "ba2b0e0f8b7b875369a2c89cb13360ff53bac436f2895cced9f479fa65eb176f  melspectrogram.onnx
70d164290c1d095d1d4ee149bc5e00543250a7316b59f31d056cff7bd3075c1f  embedding_model.onnx" | sha256sum -c -
