"""Trains the same DNN head (exact shape of cortana.onnx) with several positive frames per utterance.

    python train2.py <name> [key=value ...]

Positives: each render's windows whose end lies `pos_lo`..`pos_hi` seconds after the word's end. Negatives: every window of
a near-word / speech render, windows of positive renders that end before 55% of the word, and ACAV features.
No validation set takes part: the steps are fixed and the weights are an EMA, so nothing is picked on public false wakes.
"""
import sys, time, json, copy, torch, torch.nn as nn, threading, queue
from lib import *
from openwakeword.train import Model
def export_onnx(model, path, input_shape):
    # TorchScript exporter at opset 13: it gives the same ops as the tracked cortana.onnx, where torch 2.14's default
    # dynamo exporter writes a different graph.
    exported = copy.deepcopy(model).to("cpu")
    torch.onnx.export(exported, torch.rand(input_shape)[None,], path, opset_version=13, dynamo=False)
cfg = dict(steps=25000, lr=1e-3, n_acav=1024, n_pos=256, n_adv=256, neg_w=10.0, pos_lo=0.0, pos_hi=.64, feat="train", drop=.1, noise=.5, seed=1, ema=.999, acav_rows=1_500_000, prefix=.55, hard=True, smooth=0.0, hardfile="", n_hard=256)
name = sys.argv[1]
for a in sys.argv[2:]:
    k, v = a.split("="); cfg[k] = type(cfg[k])(eval(v)) if not isinstance(cfg[k], str) else v
print(name, cfg); torch.manual_seed(cfg["seed"]); rng = np.random.default_rng(cfg["seed"])
F, K, WS, WE = [], [], [], []
for f in cfg["feat"].split(","):
    z = np.load(WORK / f"gen/feat_{f}.npz"); F.append(z["F"]); K.append(z["K"]); WS.append(z["WS"]); WE.append(z["WE"])
F = np.concatenate(F); K = np.concatenate(K); WS = np.concatenate(WS); WE = np.concatenate(WE)
is_pos = np.isin(K, (0, 1, 5)); T = F.shape[1]; ends = np.arange(15, T)
# a window "ends" at the end of frame e: audio time (e+1) frames on the kept timeline
tt = (ends + 1)[None].repeat(len(F), 0)
sec = (tt - WE[:, None]) * .08
P = is_pos[:, None] & (sec >= cfg["pos_lo"]) & (sec <= cfg["pos_hi"])
pre_end = WS + cfg["prefix"] * (WE - WS)
Nn = (~is_pos[:, None]) | (is_pos[:, None] & (tt <= pre_end[:, None]) )
pi, pj = np.nonzero(P); ni, nj = np.nonzero(Nn); print("windows pos", len(pi), "neg", len(ni), "clips", len(F))
dev = "cuda"; X = torch.tensor(F, dtype=torch.float16).to(dev); del F
pi, pj, ni, nj = (torch.tensor(v, device=dev) for v in (pi, ends[pj], ni, ends[nj]))
win = torch.arange(-15, 1, device=dev)
take = lambda i, j: X[i[:, None], j[:, None] + win].float()
AC = np.load(ROOT / "data/features/openwakeword_features_ACAV100M_2000_hrs_16bit.npy", mmap_mode="r")
HX = torch.tensor(np.load(WORK / "gen" / cfg["hardfile"])["X"], dtype=torch.float16).to(dev) if cfg["hardfile"] else None
q = queue.Queue(64); stop = False
def loader():
    r = np.random.default_rng(cfg["seed"] + threading.get_ident() % 1000)
    while not stop:
        rows = [AC[s:s + 64] for s in r.integers(0, len(AC) - 64, cfg["n_acav"] // 64 * 8)]
        a = np.concatenate(rows); r.shuffle(a)
        for c in np.array_split(a, 8): q.put(torch.from_numpy(np.ascontiguousarray(c)))
for _ in range(5): threading.Thread(target=loader, daemon=True).start()
head = Model(n_classes=1, input_shape=(16, 96), model_type="dnn", layer_dim=64, n_blocks=1, seconds_per_example=1.28)
net = head.model.to(dev); logit = nn.Sequential(); ema = copy.deepcopy(net)
def forward(net, x):
    h = net.relu1(net.layernorm1(net.layer1(net.flatten(x))))
    for b in net.blocks: h = b(h)
    return net.last_layer(h)[:, 0]
opt = torch.optim.AdamW(net.parameters(), lr=cfg["lr"], weight_decay=1e-3); t0 = time.time(); S = cfg["steps"]
hardpool = None
for step in range(S):
    for g in opt.param_groups: g["lr"] = cfg["lr"] * min(1, step / 1000) * (0.5 + 0.5 * np.cos(np.pi * step / S)) + 1e-6
    a = q.get().to(dev, non_blocking=True).float()
    i = torch.randint(len(pi), (cfg["n_pos"],), device=dev); n = torch.randint(len(ni), (cfg["n_adv"],), device=dev)
    xp, xn = take(pi[i], pj[i]), take(ni[n], nj[n]); parts = [xp, xn, a]
    if hardpool is not None and len(hardpool): parts.append(hardpool[torch.randint(len(hardpool), (128,), device=dev)])
    if HX is not None: parts.append(HX[torch.randint(len(HX), (cfg['n_hard'],), device=dev)].float())
    x = torch.cat(parts); y = torch.zeros(len(x), device=dev); y[:cfg["n_pos"]] = 1 - cfg["smooth"]
    if cfg["noise"]: x = x + torch.randn_like(x) * cfg["noise"] * torch.rand(len(x), 1, 1, device=dev)
    if cfg["drop"]: x = x * (torch.rand(len(x), 16, 1, device=dev) > cfg["drop"] * .5) * (torch.rand_like(x) > cfg["drop"])
    lo = forward(net, x); l = nn.functional.binary_cross_entropy_with_logits(lo, y, reduction="none")
    nw = 1 + (cfg["neg_w"] - 1) * min(1, step / (S * .5))
    lp, ln = l[:cfg["n_pos"]], l[cfg["n_pos"]:]
    loss = lp.mean() + nw * ln.mean()
    opt.zero_grad(set_to_none=True); loss.backward(); nn.utils.clip_grad_norm_(net.parameters(), 1.0); opt.step()
    with torch.no_grad():
        d = min(cfg["ema"], (1 + step) / (10 + step))
        for pe, p in zip(ema.parameters(), net.parameters()): pe.lerp_(p, 1 - d)
        if cfg["hard"] and step > 2000:   # keep the highest scoring ACAV and near-word windows seen recently
            ng = x[cfg["n_pos"]:][:cfg["n_adv"] + len(a)]; top = lo[cfg["n_pos"]:][:len(ng)].topk(4).indices
            hardpool = ng[top] if hardpool is None else torch.cat([hardpool, ng[top]])[-6000:]
    if step % 2500 == 0 or step == S - 1: print(step, f"loss {loss.item():.4f} pos>.5 {(lo[:cfg['n_pos']] > 0).float().mean():.3f} acav max {torch.sigmoid(lo[cfg['n_pos'] + cfg['n_adv']:]).max():.3f} neg>.5 {(lo[cfg['n_pos']:] > 0).float().mean():.5f} {time.time() - t0:.0f}s", flush=True)
stop = True; head.model = ema.eval(); out = str(WORK / f"models/{name}.onnx"); export_onnx(ema.eval(), out, (16, 96)); json.dump(cfg, open(out.replace(".onnx", ".json"), "w")); print("exported", out)
import os; os._exit(0)
