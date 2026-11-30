"""python render_train.py <out.npz> <rounds> <seed> <pool files...>: features [N,40,96] float16, kind, ws/we frame positions (float)."""
import sys, time, os; os.environ["PYTORCH_CUDA_ALLOC_CONF"] = "expandable_segments:True"
from render import *
out, rounds, seed, files = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4:]
pool = Pool(files); r = Renderer("train", seed); rng = random.Random(seed + 7)
idx = [i for _ in range(rounds) for i in range(len(pool.meta))]; rng.shuffle(idx); B = 32
F = np.empty((len(idx), KEEP, 96), np.float16); K = np.empty(len(idx), np.int8); WS = np.empty(len(idx), np.float32); WE = np.empty(len(idx), np.float32); ID = np.array(idx); t = time.time()
for b in range(0, len(idx), B):
    ii = idx[b:b + B]; pl = [place(pool, i, rng, N, WE_FRAME * FRAME + rng.randrange(FRAME)) for i in ii]
    a = r.augment(np.stack([p[0] for p in pl]), [p[1] for p in pl]); F[b:b + len(ii)] = r.emb(a, KEEP)
    K[b:b + len(ii)] = [p[4] for p in pl]; WS[b:b + len(ii)] = [p[2] / FRAME - 12 for p in pl]; WE[b:b + len(ii)] = [p[3] / FRAME - 12 for p in pl]
    if b // B % 100 == 0: print(b, len(idx), round(time.time() - t), flush=True)
np.savez(out, F=F, K=K, WS=WS, WE=WE, ID=ID); print("saved", out, F.shape)
