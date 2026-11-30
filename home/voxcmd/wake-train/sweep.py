"""A port of voxcmd's Decider (decider.rs) over per-frame scores.
Rules: A = consecutive frames only; B = plus the shipped burst (2 of 6, mean >= 0.3); C = burst with the mean floor scaled to 0.375*threshold
(0.3 is 0.375 of the strict 0.8, so the floor does not block low thresholds). Cooldown 3 s, frame 80 ms."""
import json, numpy as np
from pathlib import Path
COOL = 38  # 3.0 s / 0.08 s = 37.5 frames: first active frame is the 38th after a trigger
W, K = 6, 2

def triggers(scores, thr, frames, burst_floor, first_only=False):
    n = len(scores); s = scores.astype(np.float64)
    above = s >= thr
    run = np.zeros(n, np.int64); r = 0
    for i in np.flatnonzero(above):  # run lengths unbounded
        pass
    # unbounded run via cumulative trick
    idx = np.arange(n)
    last_false = np.maximum.accumulate(np.where(~above, idx, -1))
    run = idx - last_false
    cand = run >= frames
    if burst_floor is not None:
        pad = np.concatenate([np.zeros(W - 1), s])
        csum = np.concatenate([[0], np.cumsum(pad)])
        win_sum = csum[W:] - csum[:-W]
        ca = np.concatenate([np.zeros(W - 1), above.astype(float)])
        cc = np.concatenate([[0], np.cumsum(ca)])
        high = cc[W:] - cc[:-W]
        cand |= (high >= K) & (win_sum / W >= burst_floor)
    cands = np.flatnonzero(cand)
    out = []; c0 = 0; j = 0
    while True:
        j = np.searchsorted(cands, c0, 'left')
        hit = None
        while j < len(cands):
            i = int(cands[j]); lo = max(c0, i - W + 1)
            seg = s[lo:i + 1]; ab = seg >= thr
            k = 0
            while k < len(ab) and ab[len(ab) - 1 - k]: k += 1
            ok = k >= frames
            if not ok and burst_floor is not None:
                ok = ab.sum() >= K and seg.sum() / W >= burst_floor
            if ok: hit = i; break
            j += 1
        if hit is None: break
        out.append(hit)
        if first_only: break
        c0 = hit + COOL
    return out
