"""python pick.py <model.onnx>...: dev recall and SEL false wakes; picks the operating point with no real voice and no TEST negatives.

Point rule (fixed before any take was scored): 3 frames. The threshold is the lowest of THRS whose SEL rate is at most
TARGET under the rule. Reported for rule A (frames only) and rule B (frames + shipped burst). No frames below 3."""
import sys, json
from evalx import *
TARGET = float(__import__("os").environ.get("TARGET", "0.5"))
def pick(path, quiet=False):
    h = Head(path); sc = neg_scores(h, "sel"); dv = {c: dev_scores(h, c) for c in ("mic", "room")}; out = {}
    for rule in "AB":
        for fr in (3,):
            pt = None
            for thr in THRS:
                fw = neg_rate(sc, thr, fr, rule)
                if fw <= TARGET and pt is None: pt = (thr, fw)
            if pt is None: continue
            thr, fw = pt; row = {"thr": thr, "fw_sel": round(fw, 2), "fw_parts": {p: round(neg_rate(sc, thr, fr, rule, p), 2) for p in ("val", "libri", "ami")}}
            for c, (s, K, src) in dv.items():
                for k, kn in ((0, "plain"), (1, "runin")):
                    m = K == k; r = recall(s[m], thr, fr, rule); row[f"{c}_{kn}"] = round(float(r.mean()), 3)
                    if c == "mic": row[f"src_{kn}"] = {a.split("-")[-2] if "-" in a else a: round(float(r[src[m] == a].mean()), 2) for a in np.unique(src)}
                    row[f"{c}_{kn}_medfr"] = float(np.median((s[m] >= thr).sum(1)))
            row["dev"] = round(np.mean([row[f"{c}_{k}"] for c in ("mic", "room") for k in ("plain", "runin")]), 3); out[f"{rule}{fr}"] = row
    return out
if __name__ == "__main__":
    for p in sys.argv[1:]:
        o = pick(p); print(Path(p).stem)
        for k, v in o.items(): print("  ", k, json.dumps(v))
