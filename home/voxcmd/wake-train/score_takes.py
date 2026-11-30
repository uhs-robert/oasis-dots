"""Scores one or more wake-head .onnx files against a folder of takes, for the old-versus-new comparison.

    python score_takes.py <takes_dir> <model.onnx> [<model2.onnx> ...] [--threshold 0.5] [--lead-silence-s 2] [--json out.json]

Takes are raw 16 kHz mono s16 files (*.s16, the format of record-takes.sh) or wavs. A take's group is its name before
the first "-" ("cortana-07" is group "cortana", "runin-exit-02" is group "runin"). The model runs on openWakeWord's
Model class (the same v0.5.1 mel and embedding models as voxcmd), 80 ms per step, from a fresh stream per take.
A take passes when its peak score reaches the threshold. The takes folder is only read.
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
import scipy.io.wavfile

FRAME_SAMPLES = 1280


def read_take(path: Path) -> np.ndarray:
    if path.suffix == ".s16":
        return np.fromfile(path, dtype="<i2")
    rate, data = scipy.io.wavfile.read(path)
    assert rate == 16000, f"{path} is {rate} Hz, expected 16000"
    return data if data.ndim == 1 else data[:, 0]


def score_take(model_path: str, samples: np.ndarray, lead_silence_s: float) -> np.ndarray:
    """Scores per 80 ms step of the take after `lead_silence_s` of silence put in front of it.

    The silence lets the head's 16-frame window fill with real silence instead of the start-up noise, which scores
    spikes on takes that begin within the first second (the 29 old takes do). Frames of the silence are not returned.
    """
    from openwakeword.model import Model

    lead = int(lead_silence_s * 16000) // FRAME_SAMPLES * FRAME_SAMPLES
    samples = np.concatenate([np.zeros(lead, dtype=np.int16), samples])
    model = Model(wakeword_models=[model_path], inference_framework="onnx")
    scores = []
    for start in range(0, len(samples) - FRAME_SAMPLES + 1, FRAME_SAMPLES):
        prediction = model.predict(samples[start: start + FRAME_SAMPLES])
        scores.append(float(next(iter(prediction.values()))))
    return np.array(scores[lead // FRAME_SAMPLES:])


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("takes_dir")
    parser.add_argument("models", nargs="+")
    parser.add_argument("--threshold", type=float, default=0.5)
    parser.add_argument("--lead-silence-s", type=float, default=2.0)
    parser.add_argument("--json")
    args = parser.parse_args()

    takes = sorted(p for p in Path(args.takes_dir).iterdir() if p.suffix in (".s16", ".wav"))
    if not takes:
        print(f"no takes in {args.takes_dir}")
        return 1
    results: dict = {}
    for model_path in args.models:
        results[model_path] = {}
        for take in takes:
            scores = score_take(model_path, read_take(take), args.lead_silence_s)
            results[model_path][take.stem] = {"peak": float(scores.max()), "peak_frame": int(scores.argmax())}

    names = [Path(m).parent.name + "/" + Path(m).name for m in args.models]
    print(f"threshold {args.threshold}; peak score (frame of peak) per take")
    print(f"{'take':24}" + "".join(f"{name[-34:]:>36}" for name in names))
    for take in takes:
        cells = ""
        for model_path in args.models:
            entry = results[model_path][take.stem]
            mark = "*" if entry["peak"] >= args.threshold else " "
            cells += f"{entry['peak']:>28.3f} ({entry['peak_frame']:>3}){mark}"
        print(f"{take.stem:24}{cells}")
    print()
    groups = sorted({take.stem.split("-")[0] for take in takes})
    for group in groups:
        stems = [t.stem for t in takes if t.stem.split("-")[0] == group]
        line = f"{group:24}"
        for model_path in args.models:
            passed = sum(results[model_path][s]["peak"] >= args.threshold for s in stems)
            line += f"{f'{passed}/{len(stems)} pass':>36}"
        print(line)
    if args.json:
        Path(args.json).write_text(json.dumps(results, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
