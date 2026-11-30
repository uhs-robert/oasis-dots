"""Held-out synthetic voices as live-like 6 s streams. cond `mic`: noise-suppressed quiet laptop mic, near field. cond `room`: general augmentation."""
import sys
from render import *
srcs = ["kokoro", "piper_en_GB-vctk-medium", "piper_en_US-joe-medium", "piper_en_US-sam-medium", "piper_en_US-norman-medium", "libritts"]
NF2 = 12 + 75; FR = 75
for cond in ("mic", "room"):
    kw = dict(gate_p=1., rir_p=.35, noise_p=1., level=(-34, -22), gate_floor=(30, 60)) if cond == "mic" else dict(gate_p=.3, rir_p=.6, noise_p=1., level=(-44, -12))
    r = Renderer("dev", 99, **kw); rng = random.Random(5); Fs, Ks, Ss = [], [], []
    for s in srcs:
        pool = Pool([WORK / f"gen/{s}_dev.npz"]); pool.speech = None; ii = list(range(len(pool.meta)))
        for b in range(0, len(ii), 16):
            L = []
            for i in ii[b:b + 16]:
                x, ws, we, k = pool.get(i); line = np.zeros(NF2 * FRAME, np.float32); at = 12 * FRAME + int((2.0 + rng.uniform(0, .6)) * SR); y = x[: len(line) - at]; line[at:at + len(y)] = y; L.append((line, peak_rms(x), k))
            a = r.augment(np.stack([l[0] for l in L]), [l[1] for l in L]); Fs.append(r.emb(a, FR).astype(np.float16)); Ks += [l[2] for l in L]; Ss += [s] * len(L)
    np.savez(WORK / f"gen/dev_{cond}.npz", F=np.concatenate(Fs), K=np.array(Ks), src=np.array(Ss)); print(cond, len(Ks))
