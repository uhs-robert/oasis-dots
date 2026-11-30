"""python score_candidate.py <model.onnx> <thr> <rule A|B> [note]: one look at the 29 takes at a point fixed beforehand. Logged in looks.jsonl."""
import os, sys, json, time
from evalx import *
from score_takes import read_take, score_take
TAKES = Path(os.environ.get("TAKES_DIR", ROOT / "takes"))   # raw 16 kHz mono *.s16 takes named cortana-* and runin-*; never in git
def takes(model): return {p.stem: score_take(model, read_take(p), 2.0).astype(np.float32) for p in sorted(TAKES.glob("*.s16"))}
def hold3(s, k=3): return max(min(s[i:i + k]) for i in range(len(s) - k + 1))
if __name__ == "__main__":
    path, thr, rule = sys.argv[1], float(sys.argv[2]), sys.argv[3]; note = " ".join(sys.argv[4:])
    sc = takes(path); g = {"plain": [n for n in sc if n.startswith("cortana-")], "runin": [n for n in sc if n.startswith("runin-")]}
    row = {"t": time.strftime("%H:%M"), "model": Path(path).stem, "thr": thr, "rule": rule, "note": note}
    for k, ns in g.items():
        row[k] = int(recall([sc[n] for n in ns], thr, 3, rule).sum()); h = sorted((float(hold3(sc[n])) for n in ns), reverse=True)
        row[k + "_hold3_at_bar"] = round(h[17 if k == "plain" else 6], 3); row[k + "_frames_over_thr"] = float(np.median([(sc[n] >= thr).sum() for n in ns]))
    h = Head(path); te = neg_scores(h, "test"); row["fw_test"] = {p or "all": round(neg_rate(te, thr, 3, rule, p), 2) for p in ("", "val", "libri", "ami")}
    with open(WORK / "looks.jsonl", "a") as f: f.write(json.dumps(row) + "\n")
    print(json.dumps(row)); np.savez(WORK / f"models/takes_{Path(path).stem}_{thr}_{rule}.npz", **sc)
    print({n: round(float(hold3(sc[n])), 2) for n in sc})
