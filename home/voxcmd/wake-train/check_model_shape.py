"""Checks that a trained head drops into voxcmd with no Rust change: same graph shape as the tracked cortana.onnx.

    python check_model_shape.py <new.onnx> [<reference.onnx>]

voxcmd's scorer (src/voice/wake/scorer.rs) loads the head with tract, input 0 fixed to [1,16,96], and reads output 0 as
the score; it never reads tensor names. So the check is input [1,16,96], output [1,1], the same op list and the same
weight shapes, then a run on random input under onnxruntime that stays inside 0..1.
"""
import sys
from collections import Counter
from pathlib import Path

import numpy as np
import onnx
import onnxruntime

REFERENCE = str(Path(__file__).resolve().parent.parent / ".local/share/voxcmd/cortana.onnx")


def describe(path: str) -> dict:
    model = onnx.load(path)
    dims = lambda value: [d.dim_value for d in value.type.tensor_type.shape.dim]
    return {
        "opset": [(o.domain, o.version) for o in model.opset_import],
        "input": dims(model.graph.input[0]),
        "output": dims(model.graph.output[0]),
        "ops": Counter(node.op_type for node in model.graph.node),
        "weights": {i.name: list(i.dims) for i in model.graph.initializer},
    }


def main(new_path: str, reference_path: str) -> int:
    new, reference = describe(new_path), describe(reference_path)
    failures = [key for key in reference if new[key] != reference[key]]
    for key in reference:
        print(f"{key}: {'same' if key not in failures else 'DIFFERENT'}")
        if key in failures:
            print(f"  reference {reference[key]}\n  new       {new[key]}")
    session = onnxruntime.InferenceSession(new_path, providers=["CPUExecutionProvider"])
    out = session.run(None, {session.get_inputs()[0].name: np.random.randn(1, 16, 96).astype(np.float32)})[0]
    in_range = out.shape == (1, 1) and 0.0 <= float(out[0, 0]) <= 1.0
    print(f"random input run: shape {out.shape} value {float(out[0, 0]):.4f} {'ok' if in_range else 'BAD'}")
    return 1 if failures or not in_range else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else REFERENCE))
