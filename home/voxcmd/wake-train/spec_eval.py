import sys
from evalx import *
z = np.load(WORK / "gen/spec.npz"); F = z["F"].astype(np.float32); src = z["src"]
def scores(h):
    out = np.zeros(F.shape[:2], np.float32)
    for i in range(0, len(F), 256):
        f = F[i:i + 256]; w = np.lib.stride_tricks.sliding_window_view(f, 16, axis=1).transpose(0, 1, 3, 2); b, t = w.shape[:2]; out[i:i + 256, 15:] = h.windows(w.reshape(b * t, 16, 96)).reshape(b, t)
    return out
for a in sys.argv[1:]:
    p, thr, rule = a.split("@"); p = {"shipped": SHIPPED, "baseline": BASELINE}.get(p, p); s = scores(Head(p))
    print(Path(p).stem, thr, rule, {k: f"{recall(s[src == k], float(thr), 3, rule).mean():.4f} ({(src == k).sum()})" for k in np.unique(src)})
