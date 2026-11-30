"""Shared pieces of the recipe: GPU stream features (mel and embedding, same as the live path), head scoring, decider port."""
import os, sys, numpy as np
from pathlib import Path
HERE = Path(__file__).resolve().parent
ROOT = Path(os.environ.get("TRAIN_ROOT", Path.home() / ".cache/voxcmd-wake-train"))   # venv, src, data (README: layout)
WORK = Path(os.environ.get("WORK_DIR", ROOT / "work"))                                 # generated clips, features, models
SR, FRAME = 16000, 1280
# The old head to compare against. Once the repo tracks the new head, the tracked file is no longer the old one, so
# OLD_ONNX names it (README: where the blob lives). Unset, the tracked file is used.
SHIPPED = os.environ.get("OLD_ONNX", str(HERE.parent / ".local/share/voxcmd/cortana.onnx"))
# The stock-recipe head the synthetic-only recipe replaced, kept only for the comparison rows. Empty skips them.
BASELINE = os.environ.get("BASELINE_ONNX", "")
RES = ROOT / "src/openWakeWord/openwakeword/resources/models"
# Samples of context in front of a frame's end that the first mel row of an embedding window needs: the streaming mel
# of frame n is the last 8 rows ending near the end of sample n*1280.

class Feats:
    def __init__(self, device="cuda"):
        import onnxruntime as ort
        ort.set_default_logger_severity(3)
        so = ort.SessionOptions(); so.intra_op_num_threads = 6
        prov = [("CUDAExecutionProvider", {"gpu_mem_limit": 3 * 2**30, "arena_extend_strategy": "kSameAsRequested"})] if device == "cuda" else []
        self.mel = ort.InferenceSession(str(RES / "melspectrogram.onnx"), so, providers=["CPUExecutionProvider"])
        self.emb = ort.InferenceSession(str(RES / "embedding_model.onnx"), so, providers=prov + ["CPUExecutionProvider"])

    def stream(self, audio):
        """[n_frames, 96] embeddings for int16 `audio`, one per 80 ms frame k, using audio up to the end of frame k.
        Frame k's embedding needs 76 mel rows, so the first 9 frames are zero-padded on the left."""
        n = len(audio) // FRAME
        a = np.concatenate([np.zeros(FRAME * 12, np.int16), audio[: n * FRAME]]).astype(np.float32)
        return self.batch(a[None])[0]

    def batch(self, a, out_frames=None, chunk=1024):
        """`a` [B, (12+n)*1280] float32 in int16 scale -> [B, n, 96] where row k covers audio up to frame k's end."""
        B, L = a.shape; n = L // FRAME - 12
        mel = self.mel.run(None, {"input": a})[0].reshape(B, -1, 32) / 10 + 2
        T = mel.shape[1]   # rows 160 hop; row r covers [160r, 160r+ 400/512)
        last = T           # last row index exclusive aligned to the end of audio
        ends = last - 8 * np.arange(n - 1, -1, -1)
        idx = ends[:, None] - 76 + np.arange(76)[None]
        out = np.empty((B * n, 96), np.float32)
        w = mel[:, idx].reshape(B * n, 76, 32, 1).astype(np.float32)
        for i in range(0, len(w), chunk):
            out[i:i + chunk] = self.emb.run(None, {"input_1": w[i:i + chunk]})[0].reshape(-1, 96)
        return out.reshape(B, n, 96)

class Head:
    def __init__(self, path):
        import onnxruntime as ort
        so = ort.SessionOptions(); so.intra_op_num_threads = 8
        import onnx
        m = onnx.load(path)
        for v in [m.graph.input[0], m.graph.output[0]]: v.type.tensor_type.shape.dim[0].dim_param = "b"
        del m.graph.value_info[:]
        self.s = ort.InferenceSession(m.SerializeToString(), so, providers=["CPUExecutionProvider"]); self.name = self.s.get_inputs()[0].name
        self.batchable = True
    def windows(self, w):
        out = np.empty(len(w), np.float32)
        for i in range(0, len(w), 4096):
            out[i:i + 4096] = self.s.run(None, {self.name: np.ascontiguousarray(w[i:i + 4096], np.float32)})[0][:, 0]
        return out
    def stream(self, emb):
        """Scores per frame from frame 15 on; earlier frames score 0 (the caller pads leading audio)."""
        from numpy.lib.stride_tricks import sliding_window_view as sw
        w = sw(emb, (16, 96))[:, 0]
        return np.concatenate([np.zeros(15, np.float32), self.windows(w)])
