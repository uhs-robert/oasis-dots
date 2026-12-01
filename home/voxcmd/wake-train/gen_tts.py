"""Synthetic speech pools with the word's start and end marked.

    python gen_tts.py <engine> <pool> <n>     engine: libritts | kokoro | piper:<voice>    pool: train | dev
                                              n: items to synthesize (one that fails a check is left out)

A pool is gen/<engine>_<pool>.npz: `pcm` int16 16 kHz joined, `off` offsets [N+1], `ws`/`we` the wake word's start and
end sample in the clip (-1 for negatives), `kind` (0 plain, 1 run-in one pass, 2 near word, 3 near word + command,
4 speech without the word, 5 word inside a sentence), `text`.
Run-ins are ONE synthesis pass ("cortana exit" as one utterance), and the word end comes from the model's own phoneme
durations, so the label does not depend on joining two clips.
Voices: train = libritts speakers with id%10 != 0, 28 Kokoro voices and blends of two, 6 Piper voices.
dev = libritts speakers id%10 == 0, 13 other Kokoro voices, vctk, joe, sam, norman (models never used in training).
"""
import json, os, random, sys, unicodedata, zlib
import numpy as np, scipy.signal, torch
from lib import *
from near_words import near_word_texts
from piper.phonemize_espeak import EspeakPhonemizer
ESP = EspeakPhonemizer()

WORD_US = ["kɔːɹtˈɑːnə"] * 5 + ["kɔːɹtˈænə"] * 3 + ["kɔɹtˈɑːnə", "kɚtˈɑːnə", "kɚtˈænə", "kɔːɹtˈɑːnɐ", "kɔːɹtˈɑːnʌ", "kˈɔːɹtɑːnə", "kɔːtˈɑːnə", "kəɹtˈɑːnə", "kɑːɹtˈɑːnə"]
NEAR_IPA = ["kɔːɹtˈiːnə", "kɔːɹtˈoʊnə", "kɔːɹtˈeɪnə", "kɔːɹdˈɛlɪə", "mɔːɹtˈɑːnə", "fɔːɹtˈuːnə", "kæntˈɑːnə", "kɑːɹtˈuːn", "kɔːɹtˈɛz", "kɔːɹnˈɪʃ", "kwɔːɹtə", "kˈɜːtənz", "kɔːɹt", "kɔːɹtˈɑː", "kɔːɹtˈæn", "tˈɑːnə", "tˈænə", "ɔːɹtˈɑːnə", "kɔːɹmˈɑːnə", "kɔːɹpˈɑːnə", "sˈoʊnɑːtə", "mɑːntˈænə", "sæntˈænə", "ˈɑːnə", "bənˈænə", "kɔːɹɪˈændɚ", "kəntˈeɪnɚ", "kɔːɹtəsˌoʊn", "kˈætələnə", "ɡɔːɹtˈɑːnə", "kɔːɹtˈɛnə", "pɔːɹtˈɑːnə", "kɔːltˈɑːnə", "kɔːɹsˈɑːnə", "kɔːɹɡˈɑːnə"]
CMDS = [l.strip() for l in open(ROOT / "data/command_phrases.txt") if l.strip()]
CMDS += ["what time is it", "play some music", "open the browser", "turn off the lights", "set a timer", "next", "pause", "type this", "search for pizza", "go back", "scroll down", "help", "undo", "yes", "no", "are you there", "listen", "wake up", "where is my phone", "mute", "screenshot", "lock the screen", "show me the weather", "i need you"]
SENT = ["i told him about it yesterday", "the meeting starts at ten", "can you pass me the salt", "it was a quarter past nine", "we went to the court on a monday", "she bought a carton of milk", "that is not what i meant", "let me check the calendar", "he said he would be gone by then", "the report is due on friday", "i like coffee more than tea", "did you see the game last night", "according to him it was fine", "they are going to montana for a week", "put the cart on a trailer", "the quartet played on and on", "he is an accountant in a small town", "close the curtain and come here", "of course it can not be done", "i could not agree more"]
LEADIN = ["hey", "okay", "so", "well then", "ask", "hi", "um", "now"]

def ipa(text): return "".join("".join(s) if not isinstance(s, str) else s for s in ESP.phonemize("en-us", text))

def make_items(n, seed, weights):
    rng = random.Random(seed); near = near_word_texts(2500, seed); out = []
    for _ in range(n):
        k = rng.choices([0, 1, 2, 3, 4, 5], weights)[0]; w = rng.choice(WORD_US)
        pre, post = "", ""
        if k == 0: post = rng.choice(["", ".", "!", "?", ","]); core = w
        elif k == 1: core = w; post = rng.choice([" "] * 8 + [", "]) + ipa(rng.choice(CMDS if rng.random() < .85 else SENT))
        elif k == 5: core = w; pre = ipa(rng.choice(LEADIN if rng.random() < .6 else SENT)) + rng.choice([" ", ", "]); post = rng.choice(["", " " + ipa(rng.choice(CMDS))])
        elif k in (2, 3):
            core = rng.choice(NEAR_IPA) if rng.random() < .5 else ipa(rng.choice(near))
            if k == 3: post = " " + ipa(rng.choice(CMDS))
        else: core = ipa(rng.choice(CMDS + SENT))
        out.append((k, pre, core, post))
    return out

def save(path, recs):
    off = np.cumsum([0] + [len(r[0]) for r in recs])
    np.savez(path, pcm=np.concatenate([r[0] for r in recs]), off=off, ws=np.array([r[1] for r in recs]), we=np.array([r[2] for r in recs]),
             kind=np.array([r[3] for r in recs], np.int8), text=np.array([r[4] for r in recs]))
    print(path, len(recs), f"{off[-1]/SR/3600:.2f} h", np.bincount([r[3] for r in recs]))

def finish(audio, rate, ws, we, kind, text):
    """Resamples to 16 kHz, normalizes to peak 0.7, trims quiet ends."""
    g = np.gcd(rate, SR); a = scipy.signal.resample_poly(audio.astype(np.float32), SR // g, rate // g)
    p = np.abs(a).max()
    if p < 1e-4: return None
    a = a / p * .7; loud = np.flatnonzero(np.abs(a) > .7 * 10 ** (-40 / 20)); s = max(0, loud[0] - 160); e = min(len(a), loud[-1] + 160)
    if kind in (0, 1, 5):
        ws = max(0, int(ws * SR / rate) - s); we = min(int(we * SR / rate), e) - s
        if we - ws < .2 * SR or we - ws > 1.3 * SR: return None
    else: ws = we = -1
    a = a[s:e]
    return ((np.clip(a, -1, 1) * 32767).astype(np.int16), ws, we, kind, text)

def ids_with_marks(id_map, pre, core, post):
    """Piper ids and the id index range of `core`; blanks count to the phoneme before them."""
    nfd = lambda s: list(unicodedata.normalize("NFD", s))
    ids = list(id_map["^"]) + list(id_map["_"]); marks = []
    for part in (pre, core, post):
        a = len(ids)
        for ph in nfd(part):
            if ph in id_map: ids += list(id_map[ph]) + list(id_map["_"])
        marks.append((a, len(ids)))
    ids += list(id_map["$"])
    return ids, marks[1][0], marks[1][1] - 1   # leave out the blank after the last phoneme of the word

def libritts(pool, n, seed, weights):
    import piper_sample_generator.__main__ as G
    from piper_train.vits import commons
    path = ROOT / "data/piper/en_US-libritts_r-medium.pt"; cfg = json.load(open(f"{path}.json")); idm = cfg["phoneme_id_map"]
    model = torch.load(path, weights_only=False).eval().cuda()
    spk = [i for i in range(cfg["num_speakers"]) if (i % 10 == 0) == (pool == "dev")]
    rng = random.Random(seed + 1); torch.manual_seed(seed); items = make_items(n, seed, weights)
    items.sort(key=lambda x: len(x[1]) + len(x[2]) + len(x[3])); recs = []; B = 48
    items = [x for x in items if len(x[1]) + len(x[2]) + len(x[3]) < 60]
    batches = []; cur = []
    for x in items:
        L = len(x[1]) + len(x[2]) + len(x[3]); cur.append(x)
        if len(cur) >= (48 if L < 25 else 24 if L < 40 else 12): batches.append(cur); cur = []
    if cur: batches.append(cur)
    for bi, b in enumerate(batches):
        if bi % 50 == 0: print(bi, len(batches), flush=True); torch.cuda.empty_cache()
        im = [ids_with_marks(idm, *x[1:]) for x in b]; L = max(len(i[0]) for i in im)
        ph = [i[0] + [1] * (L - len(i[0])) for i in im]
        s1 = torch.LongTensor([rng.choice(spk) for _ in b]); s2 = torch.LongTensor([rng.choice(spk) if rng.random() < .5 else int(s1[j]) for j in range(len(b))])
        with torch.no_grad():
            au, ps = G.generate_audio(model, s1, s2, ph, rng.choice([.3, .5]), rng.choice([.5, .667, .8, .95]), rng.choice([.6, .8, 1.0]), rng.uniform(.65, 1.4), None)
        au = au.cpu().numpy(); ps = ps.cpu().numpy()
        for j, x in enumerate(b):
            d = ps[j].flatten(); c = np.concatenate([[0], np.cumsum(d)]); n_ids = len(im[j][0])
            a = au[j, 0, : int(c[n_ids])]
            r = finish(a, cfg["audio"]["sample_rate"], c[im[j][1]], c[im[j][2]], x[0], "|".join(x[1:]))
            if r: recs.append(r)
    return recs

def piper_onnx(voice, pool, n, seed, weights):
    import onnx, onnxruntime as ort
    f = str(WORK / f"dl/piper/{voice}.onnx"); cfg = json.load(open(f + ".json")); idm = cfg["phoneme_id_map"]
    m = onnx.load(f); node = [x for x in m.graph.node if x.op_type == "Ceil"][0]
    m.graph.output.append(onnx.helper.make_tensor_value_info(node.output[0], onnx.TensorProto.FLOAT, None))
    so = ort.SessionOptions(); so.intra_op_num_threads = 3; so.log_severity_level = 3
    s = ort.InferenceSession(m.SerializeToString(), so, providers=["CPUExecutionProvider"])
    rng = random.Random(seed + 1); recs = []; ns = cfg["num_speakers"]; hop = cfg.get("hop_length", 256); names = [i.name for i in s.get_inputs()]
    for x in make_items(n, seed, weights):
        ids, a, b = ids_with_marks(idm, *x[1:])
        feed = {"input": np.array([ids], np.int64), "input_lengths": np.array([len(ids)], np.int64), "scales": np.array([rng.choice([.5, .667, .8]), rng.uniform(.7, 1.35), rng.choice([.6, .8, 1.])], np.float32)}
        if "sid" in names: feed["sid"] = np.array([rng.randrange(ns)], np.int64)
        au, d = s.run(None, feed); d = d.reshape(-1); c = np.concatenate([[0], np.cumsum(d)]) * hop
        r = finish(au.reshape(-1), cfg["audio"]["sample_rate"], c[a], c[b], x[0], "|".join(x[1:]))
        if r: recs.append(r)
    return recs

KDEV = ["af_sarah", "af_nicole", "am_michael", "am_puck", "am_eric", "am_onyx", "bm_lewis", "bf_emma", "em_alex", "hm_psi", "if_sara", "pm_alex", "ff_siwis"]
def kokoro(pool, n, seed, weights):
    import onnxruntime as ort
    so = ort.SessionOptions(); so.intra_op_num_threads = 4; so.log_severity_level = 3
    s = ort.InferenceSession(str(WORK / "dl/kokoro/model.onnx"), so, providers=[("CUDAExecutionProvider", {"gpu_mem_limit": 2 * 2**30, "arena_extend_strategy": "kSameAsRequested"}), "CPUExecutionProvider"])
    vocab = json.load(open(WORK / "dl/kokoro/tokenizer.json"))["model"]["vocab"]
    names = sorted(p.stem for p in (WORK / "dl/kokoro/voices").glob("*.bin"))
    names = [v for v in names if (v in KDEV) == (pool == "dev")]; voices = {v: np.fromfile(WORK / f"dl/kokoro/voices/{v}.bin", np.float32).reshape(-1, 256) for v in names}
    rng = random.Random(seed + 1); recs = []
    for x in make_items(n, seed, weights):
        parts = [[vocab[c] for c in p if c in vocab] for p in x[1:]]
        ids = [0] + sum(parts, []) + [0]; a = 1 + len(parts[0]); b = a + len(parts[1])
        v1 = voices[rng.choice(names)]; st = v1[len(ids) - 2]
        if pool == "train" and rng.random() < .6: t = rng.uniform(.2, .8); st = t * st + (1 - t) * voices[rng.choice(names)][len(ids) - 2]
        wav, d = s.run(None, {"input_ids": np.array([ids], np.int64), "style": st[None].astype(np.float32), "speed": np.array([rng.uniform(.75, 1.4)], np.float32)})
        wav = wav.reshape(-1); d = d.reshape(-1).astype(float); c = np.concatenate([[0], np.cumsum(d)]) * (len(wav) / d.sum())
        r = finish(wav, 24000, c[a], c[b], x[0], "|".join(x[1:]))
        if r: recs.append(r)
    return recs

if __name__ == "__main__":
    engine, pool, n = sys.argv[1], sys.argv[2], int(sys.argv[3])
    seed = zlib.crc32(f"{engine}{pool}".encode()) % 100000
    weights = [.22, .32, .18, .12, .08, .08] if pool == "train" else [.45, .55, 0, 0, 0, 0]
    out = WORK / f"gen/{engine.replace(':', '_')}_{pool}.npz"
    f = {"libritts": libritts, "kokoro": kokoro}.get(engine)
    recs = f(pool, n, seed, weights) if f else piper_onnx(engine.split(":")[1], pool, n, seed, weights)
    save(out, recs)
