"""Scores heads on synthetic held-out streams and on public negatives, through the decider port."""
import json, sys
from lib import *
from sweep import triggers
THRS = [.01,.02,.03,.05,.07,.1,.15,.2,.25,.3,.35,.4,.45,.5,.55,.6,.65,.7,.75,.8,.85,.9,.95,.98]
def rule_floor(rule, thr): return {"A": None, "B": .3, "C": .375 * thr}[rule]
def neg_scores(head, split):
    z = np.load(WORK / f"gen/neg_{split}.npz"); return {k: head.stream(z[k].astype(np.float32)) for k in z.files}
def neg_hours(sc, pre=""): return sum(len(v) for k, v in sc.items() if k.startswith(pre)) * .08 / 3600
def neg_rate(sc, thr, fr, rule, pre=""):
    return sum(len(triggers(v, thr, fr, rule_floor(rule, thr))) for k, v in sc.items() if k.startswith(pre)) / neg_hours(sc, pre)
def dev_scores(head, cond):
    z = np.load(WORK / f"gen/dev_{cond}.npz"); F = z["F"].astype(np.float32); out = np.zeros((len(F), F.shape[1]), np.float32)
    for i in range(0, len(F), 256):
        f = F[i:i + 256]; w = np.lib.stride_tricks.sliding_window_view(f, 16, axis=1).transpose(0, 1, 3, 2); b, t = w.shape[:2]
        out[i:i + 256, 15:] = head.windows(w.reshape(b * t, 16, 96)).reshape(b, t)
    return out, z["K"], z["src"]
def recall(sc, thr, fr, rule): return np.array([bool(triggers(s, thr, fr, rule_floor(rule, thr), True)) for s in sc])
