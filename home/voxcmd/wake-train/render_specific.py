"""Specificity set in the take format (2 s digital silence, then one utterance through the mic simulation), no wake word in it:
gen/spec.npz F [N,75,96], src. near_*: near words (held-out voices; 5 of 10 spoken words and 1 of 25 phoneme strings also occur in the training texts); real_*: LibriSpeech test-clean utterances."""
import sys, io, tarfile, soundfile, random
import gen_tts as G
from render import *
UNSEEN = ["kɔːɹtˈɑːdoʊ", "fɑːntˈɑːnə", "kətˈɑːnə", "kˈæntɹə", "kwɪntˈɑːnə", "tɪɹˈɑːnə", "həvˈænə", "kˌæɹəlˈaɪnə", "dʒɔːɹdˈɑːnoʊ", "kˈɔːɹnɚ ɔn ə", "kˈɔːt ɔn ə", "kˈɔːɹtəkəl", "kˈɔːɹdʒi", "pɚtˈeɪnɪŋ", "kɚtˈeɪlɪŋ", "kɔːɹˈoʊnə", "kˈɑːɹtən ʌv mɪlk", "kˈɔːɹnət", "bɔːɹtˈɑːnə", "kɔːɹtʃˈɑːnə", "ɡɪtˈɑːɹnə", "kɔːɹtˈɑːnəm", "kɔːɹtˈɑːɹə", "vˈɑːntɑːnə", "sɚtˈænə"]
if __name__ == "__main__":
    rng = random.Random(77); G.NEAR_IPA = UNSEEN; G.near_word_texts = lambda n, s: ["Fontana", "Santana", "Quintana", "cortado", "Catalina", "curtains", "coordinate", "quarter to nine", "cordial", "courtyard"] * 20
    items = {}
    for e, f in (("kokoro", G.kokoro), ("vctk", lambda p, n, s, w: G.piper_onnx("en_GB-vctk-medium", p, n, s, w))):
        items[f"near_{e}"] = [(r[0].astype(np.float32) / 32768) for r in f("dev", 400, 4242, [0, 0, .5, .5, 0, 0])]
    t = tarfile.open(WORK / "dl/libri/test-clean.tar.gz"); utt = []
    for m in t:
        if m.name.endswith(".flac"):
            x, sr = soundfile.read(io.BytesIO(t.extractfile(m).read()), dtype="float32"); utt.append(x[: 4 * SR])
    rng.shuffle(utt); items["real_libri"] = utt[:2000]
    Fs, Ss = [], []; NF2 = 12 + 75
    for s, xs in items.items():
        for kind in ("gated", "zeros"):     # gated: noise-suppression sim. zeros: utterance as is between digital zeros.
            r = Renderer("dev", 123, gate_p=1., rir_p=.2, noise_p=1., level=(-34, -22), gate_floor=(30, 60)); B = 16
            for b in range(0, len(xs), B):
                L = []
                for x in xs[b:b + B]:
                    line = np.zeros(NF2 * FRAME, np.float32); at = 12 * FRAME + int((2 + rng.uniform(0, .5)) * SR); y = x[: len(line) - at]; line[at:at + len(y)] = y; L.append((line, peak_rms(x)))
                if kind == "gated": a = r.augment(np.stack([l[0] for l in L]), [l[1] for l in L])
                else: a = torch.tensor(np.stack([np.round(l[0] / max(l[1], 1e-3) * 10 ** (rng.uniform(-34, -22) / 20) * 32768) for l in L]), dtype=torch.float32, device="cuda")
                Fs.append(r.emb(a.float(), 75).astype(np.float16)); Ss += [f"{s}_{kind}"] * len(L)
    np.savez(WORK / "gen/spec.npz", F=np.concatenate(Fs), src=np.array(Ss)); print(len(Ss))
