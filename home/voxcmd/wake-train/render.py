"""Renders TTS pools into live-like audio and [40,96] stream embeddings, on the GPU.

Each difference from openWakeWord's stock feature step answers a measured mismatch with a real laptop mic:
- mel rows are computed per 80 ms chunk as the live listener does. The mel model clamps at (loudest bin of its input - 80 dB),
  and openWakeWord's batch path clamps over a whole batch, which hides the near-digital silence a noise-suppressed mic gives.
- a noise-suppression simulation (spectral gate with a deep floor) and quantization to int16 at low levels;
- tilt and band-limit EQ for a laptop mic, speed and pitch change, wide level range;
- the word's end sits at a known frame, so the trainer can label several frames after it.
"""
import numpy as np, torch, random, soundfile
from lib import *
from common import read_wav_16k
import os
WARP_P, WARP = (.4, (.87, 1.15)) if os.environ.get("WARP", "") == "" else (.8, (.72, 1.2))   # WARP=wide adds lower and slower voices
NF = 52; N = NF * FRAME; KEEP = 40; WE_FRAME = 12 + 20   # the word ends inside frame 32 of 52, frame 20 of the 40 kept

class TorchMel:
    def __init__(self):
        import onnx
        from onnx import numpy_helper as nh
        m = onnx.load(str(RES / "melspectrogram.onnx")); w = {i.name: torch.tensor(nh.to_array(i)) for i in m.graph.initializer}
        self.re = w["0.stft.conv_real.weight"].cuda(); self.im = w["0.stft.conv_imag.weight"].cuda(); self.W = w["1.melW"].cuda()
        self.bare = None
    def __call__(self, a):
        """[B, n*1280] float int16-scale -> [B, (n-1)*8, 32]; chunk k covers samples k*1280-480..(k+1)*1280, own clamp."""
        B, L = a.shape
        spec = torch.nn.functional.conv1d(a[:, None, 1280 - 480:], self.re, stride=160) ** 2 + torch.nn.functional.conv1d(a[:, None, 1280 - 480:], self.im, stride=160) ** 2
        mel = spec.transpose(1, 2) @ self.W          # [B, T, 32], T=(L-800-512)//160+1 = (n-1)*8
        db = 10 * torch.log10(mel.clamp_min(1e-10)); T = db.shape[1] // 8 * 8
        db = db[:, :T].reshape(B, T // 8, 8 * 32); db = torch.maximum(db, db.max(-1, keepdim=True).values - 80)
        return db.reshape(B, T, 32) / 10 + 2

class Embedder:
    def __init__(self): self.mel = TorchMel(); self.f = Feats()
    def __call__(self, a, n_out):
        mel = self.mel(a).cpu().numpy(); torch.cuda.empty_cache(); B, T, _ = mel.shape
        ends = T - 8 * np.arange(n_out - 1, -1, -1); w = mel[:, ends[:, None] - 76 + np.arange(76)[None]].reshape(-1, 76, 32, 1)
        out = np.empty((len(w), 96), np.float32)
        for i in range(0, len(w), 256): out[i:i + 256] = self.f.emb.run(None, {"input_1": w[i:i + 256]})[0].reshape(-1, 96)
        return out.reshape(B, n_out, 96)

def load_backgrounds(split):
    fs = sorted((ROOT / "data/background_16k").glob("*.wav")); fs = fs[900:] if split == "dev" else fs[:900]
    out = [read_wav_16k(p) for p in fs]
    return [x / (np.sqrt((x ** 2).mean()) + 1e-6) for x in out if len(x) > 5 * SR and np.abs(x).max() > 1e-3]
def load_rirs(split):
    fs = sorted((ROOT / "data/mit_rirs").glob("*.wav")); fs = fs[240:] if split == "dev" else fs[:240]
    R = np.zeros((len(fs), 8000), np.float32)
    for i, p in enumerate(fs):
        x = read_wav_16k(p); k = np.abs(x).argmax(); x = x[max(0, k - 8):][:8000]; R[i, :len(x)] = x / np.sqrt((x ** 2).sum())
    return torch.tensor(R)

class Renderer:
    def __init__(self, split, seed=0, gate_p=.5, rir_p=.5, noise_p=.75, level=(-44, -8), gate_floor=(15, 60)):
        self.rng = random.Random(seed); self.np = np.random.default_rng(seed); torch.manual_seed(seed)
        self.bg = load_backgrounds(split); self.rir = load_rirs(split).cuda(); self.emb = Embedder()
        self.gate_p, self.rir_p, self.noise_p, self.level, self.gate_floor = gate_p, rir_p, noise_p, level, gate_floor
    def noise(self, n):
        if self.rng.random() < .7:
            x = self.rng.choice(self.bg); s = self.rng.randrange(max(1, len(x) - n)); y = x[s:s + n]
            return np.resize(y, n)
        w = np.fft.rfft(self.np.standard_normal(n)); f = np.arange(len(w)); f[0] = 1; y = np.fft.irfft(w / f ** self.rng.uniform(0, 1.0), n)
        return y / y.std()
    def augment(self, speech, spk_rms):
        """speech [B,n] float, spk_rms [B] loudness of the main utterance -> int16-scale float tensor [B,n]."""
        B, n = speech.shape; rng = self.rng; U = lambda a, b: torch.tensor([rng.uniform(a, b) for _ in range(B)], device="cuda")
        P = lambda p: torch.tensor([rng.random() < p for _ in range(B)], device="cuda")
        x = torch.tensor(speech, dtype=torch.float32, device="cuda"); rms = torch.tensor(spk_rms, dtype=torch.float32, device="cuda")
        nf = 1 << 17 if n > 60000 else 1 << 16; nf = max(nf, 2 * n)
        R = self.rir[torch.randint(len(self.rir), (B,))]; wet = torch.fft.irfft(torch.fft.rfft(x, nf) * torch.fft.rfft(R, nf), nf)[:, :n]
        x = torch.where(P(self.rir_p)[:, None], wet, x)
        ns = torch.tensor(np.stack([self.noise(n) for _ in range(B)]), dtype=torch.float32, device="cuda")
        gated = P(self.gate_p)
        snr = torch.where(gated, U(8, 40), U(-3, 35)); amp = rms * 10 ** (-snr / 20) * P(self.noise_p)
        x = x + ns * amp[:, None]
        F = torch.fft.rfft(x, n); fr = torch.linspace(0, 8000, F.shape[1], device="cuda")
        pts = torch.log(torch.tensor([60., 200, 500, 1200, 2500, 4500, 8000], device="cuda")); g = torch.randn(B, 7, device="cuda") * U(0, 5)[:, None]
        lf = torch.log(fr.clamp_min(60)); i = (torch.searchsorted(pts, lf) - 1).clamp(0, 5); t = (lf - pts[i]) / (pts[i + 1] - pts[i])
        db = g[:, i] * (1 - t) + g[:, i + 1] * t
        tilt = U(-6, 1)[:, None] * torch.log2(fr.clamp_min(1000)[None] / 1000)
        lp = torch.where(P(.35), U(3000, 7500), torch.full((B,), 9e9, device="cuda")); hp = torch.where(P(.5), U(40, 250), torch.full((B,), 1., device="cuda"))
        db = db + tilt - 10 * torch.log10(1 + (fr[None] / lp[:, None]) ** 8) - 10 * torch.log10(1 + (hp[:, None] / fr.clamp_min(1)[None]) ** 4)
        x = torch.fft.irfft(F * 10 ** (db / 20), n)
        win = torch.hann_window(512, device="cuda"); S = torch.stft(x, 512, 128, window=win, return_complex=True); mag = S.abs()
        nfl = torch.quantile(mag[:, :, ::4], U(.1, .3).mean().item(), dim=2, keepdim=True); fl = 10 ** (-U(*self.gate_floor) / 20)[:, None, None]
        G = ((mag - U(1.5, 4)[:, None, None] * nfl) / (mag + 1e-9)).clamp_min(0); G = torch.maximum(G, fl)
        G = torch.nn.functional.avg_pool1d(G, 5, 1, 2)
        e = (mag ** 2).sum(1).sqrt(); e = torch.nn.functional.max_pool1d(e[:, None], 9, 1, 4)[:, 0]; pk = e.max(1, keepdim=True).values
        low = (e < pk * 10 ** (-U(25, 45) / 20)[:, None]).float(); low = torch.nn.functional.avg_pool1d(low[:, None], 9, 1, 4)[:, 0]
        G = G * (10 ** (-low * U(0, 40)[:, None] / 20))[:, None]
        y = torch.istft(S * G, 512, 128, window=win, length=n); x = torch.where(gated[:, None], y, x)
        cur = torch.nn.functional.avg_pool1d((x ** 2)[:, None], 320, 160)[:, 0].max(1).values.sqrt() + 1e-9
        x = x / cur[:, None] * 10 ** (U(*self.level) / 20)[:, None] * 32768
        clip = P(.05); x = torch.where(clip[:, None], x * U(1.5, 4)[:, None], x)
        dither = P(.3)[:, None] * torch.randn_like(x) * U(.2, 2)[:, None]
        return torch.round(x + dither).clamp(-32768, 32767)

class Pool:
    def __init__(self, files):
        self.pcm, self.meta = [], []
        for f in files:
            z = np.load(f); pcm = z["pcm"]; off = z["off"]
            self.meta += list(zip([len(self.pcm)] * (len(off) - 1), off[:-1].tolist(), off[1:].tolist(), z["ws"].tolist(), z["we"].tolist(), z["kind"].tolist()))
            self.pcm.append(pcm)
        self.speech = [i for i, m in enumerate(self.meta) if m[5] in (2, 3, 4)] or None
    def get(self, i):
        f, a, b, ws, we, k = self.meta[i]; return self.pcm[f][a:b].astype(np.float32) / 32768, ws, we, k

def warp(x, r):
    n = int(len(x) / r); return np.interp(np.arange(n) * r, np.arange(len(x)), x).astype(np.float32)
def peak_rms(x):
    m = len(x) // 320; return float(np.sqrt((x[:m * 320].reshape(m, 320) ** 2).mean(1)).max()) if m else 1e-3

def place(pool, i, rng, total=N, we_at=None):
    """Puts clip i on a `total`-sample timeline with its word ending near `we_at` (else randomly), plus other speech around."""
    x, ws, we, k = pool.get(i)
    if rng.random() < WARP_P: r = rng.uniform(*WARP); x = warp(x, r); ws, we = int(ws / r), int(we / r)
    line = np.zeros(total, np.float32)
    if k in (0, 1, 5): start = we_at - we
    else: start = rng.randrange(int(.2 * SR), total - min(len(x), total // 2))
    def put(y, at):
        a = max(0, at); b = min(total, at + len(y))
        if b > a: line[a:b] += y[a - at:b - at]
    put(x, start)
    if pool.speech:
        if rng.random() < .3:
            y = pool.get(rng.choice(pool.speech))[0] * rng.uniform(.4, 1.1); put(y, start - len(y) - int(rng.uniform(.03, 1.2) * SR))
        if rng.random() < (.3 if k in (0, 2, 4) else .1):
            y = pool.get(rng.choice(pool.speech))[0] * rng.uniform(.4, 1.1); put(y, start + len(x) + int(rng.uniform(.05, .9) * SR))
    return line, peak_rms(x), start + ws, start + we, k
