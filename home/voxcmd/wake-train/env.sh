# shellcheck shell=bash
# Source this before any script here: it puts the venv first and gives onnxruntime-gpu the CUDA 12 libraries that the
# torch wheels ship (the system has CUDA 13, which onnxruntime-gpu 1.23 cannot load).
# TRAIN_ROOT holds venv/, src/ and data/. WORK_DIR holds the generated clips, features and models (about 7 GB).
TRAIN_ROOT="${TRAIN_ROOT:-$HOME/.cache/voxcmd-wake-train}"
WORK_DIR="${WORK_DIR:-$TRAIN_ROOT/work}"
export TRAIN_ROOT WORK_DIR
export PATH="$TRAIN_ROOT/venv/bin:$PATH"
_sp="$TRAIN_ROOT/venv/lib/python3.10/site-packages"
_libs=$(ls -d "$_sp"/nvidia/*/lib 2>/dev/null | tr '\n' ':' || true)
export LD_LIBRARY_PATH="${_libs}${LD_LIBRARY_PATH:-}"
export PYTHONPATH="$TRAIN_ROOT/src/piper-sample-generator${PYTHONPATH:+:$PYTHONPATH}"
unset _sp _libs
