"""Stream embeddings of public real speech that no training sees -> gen/neg_<set>.npz (one array per file; files stay separate streams).
TEST: LibriSpeech test-clean, AMI far-field (other meetings than SEL), odd 10-minute blocks of the openWakeWord validation features.
SEL: LibriSpeech dev-clean, AMI far-field, even blocks. SEL picks thresholds and recipe; TEST is only read for the final rates."""
import sys, io, tarfile, soundfile, hashlib
from render import *
AMI_TEST = {"ES2002a", "ES2005b", "ES2009c", "IS1001b", "IS1004c", "TS3003b", "TS3006c", "EN2001a", "EN2002b", "EN2004a", "EN2005a"}
E = Embedder()
def embed(x):
    n = len(x) // FRAME; out = []; pad = np.concatenate([np.zeros(FRAME * 13, np.float32), x[: n * FRAME].astype(np.float32)])
    C = 400   # frames per chunk
    for s in range(0, n, C):
        m = min(C, n - s); seg = pad[s * FRAME: (s + m + 13) * FRAME]   # 13 frames of context; the mel drops the first
        a = torch.tensor(seg[None], device="cuda"); out.append(E(a, m)[0])
    return np.concatenate(out).astype(np.float16)
def libri(name):
    t = tarfile.open(WORK / f"dl/libri/{name}.tar.gz"); by = {}
    for m in t:
        if m.name.endswith(".flac"):
            spk = "/".join(m.name.split("/")[2:4]); x, sr = soundfile.read(io.BytesIO(t.extractfile(m).read()), dtype="int16"); assert sr == SR; by.setdefault(spk, []).append(x)
    return {k.replace("/", "_"): embed(np.concatenate(v)) for k, v in by.items()}
def ami(want):
    out = {}
    for p in sorted((WORK / "dl/ami").glob("*.wav")):
        if "Array1" in p.name: continue
        if (p.name.split(".")[0] in AMI_TEST) == want:
            x, sr = soundfile.read(p, dtype="int16"); assert sr == SR; out[p.name.split(".")[0]] = embed(x if x.ndim == 1 else x[:, 0])
    return out
def val(odd):
    v = np.load(ROOT / "data/features/validation_set_features.npy", mmap_mode="r"); B = 7500
    return {f"b{i}": np.array(v[i * B:(i + 1) * B], np.float16) for i in range(len(v) // B + 1) if (i % 2 == 1) == odd and len(v[i * B:(i + 1) * B]) > 16}
if __name__ == "__main__":
    for split, tar, odd in (("sel", "dev-clean", False), ("test", "test-clean", True)):
        sets = {"libri": libri(tar), "ami": ami(split == "test"), "val": val(odd)}
        flat = {f"{k}/{n}": a for k, d in sets.items() for n, a in d.items()}
        np.savez(WORK / f"gen/neg_{split}.npz", **flat)
        print(split, {k: round(sum(len(a) for a in d.values()) * .08 / 3600, 2) for k, d in sets.items()})
