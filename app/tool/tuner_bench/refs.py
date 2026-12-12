"""Run reference pitch detectors on the bench signals.

Each output row is [end time of the analysed audio in s, Hz or None]; None
means that detector said "no pitch" (its own voicing decision).
"""
import json, os, sys, time
import numpy as np
import aubio, librosa
from scipy.signal import resample_poly

D = sys.argv[1]
man = json.load(open(os.path.join(D, "manifest.json")))
N, H, FMIN, FMAX = 2048, 1024, 60.0, 1400.0
res = {}
timing = {}


def tick(name, t0):
    timing[name] = timing.get(name, 0) + time.perf_counter() - t0


import torch, torchcrepe
torch.set_num_threads(4)

for e in man:
    x = np.fromfile(os.path.join(D, e["name"] + ".raw"), dtype=np.float32)
    sr = e["sr"]
    r = {}
    ends = [(i * H + N) / sr for i in range((len(x) - N) // H + 1)]

    # librosa YIN (no voicing decision: always returns a value)
    t0 = time.perf_counter()
    f = librosa.yin(x.astype(np.float64), fmin=FMIN, fmax=FMAX, sr=sr, frame_length=N,
                    hop_length=H, center=False)
    tick("librosa_yin", t0)
    r["librosa_yin"] = [[t, float(v)] for t, v in zip(ends, f)]

    # librosa pYIN with HMM smoothing, 2-cent pitch bins
    t0 = time.perf_counter()
    f, voiced, prob = librosa.pyin(x.astype(np.float64), fmin=FMIN, fmax=FMAX, sr=sr,
                                   frame_length=N, hop_length=H, center=False, resolution=0.02,
                                   switch_prob=0.1)
    tick("librosa_pyin", t0)
    # default switch_prob (0.01) leaves the HMM stuck "unvoiced" after the
    # silent lead-in, so every pluck came back empty; 0.1 fixes that
    r["librosa_pyin"] = [[t, float(v) if vo else None] for t, v, vo in zip(ends, f, voiced)]

    # aubio yin and yinfft, streaming like a live tuner
    for method, gate in (("yin", 0.8), ("yinfft", 0.5)):
        p = aubio.pitch(method, N, H, sr)
        p.set_unit("Hz")
        if method == "yin":
            p.set_tolerance(0.15)
        rows = []
        t0 = time.perf_counter()
        for i in range(len(x) // H):
            v = float(p(x[i * H:(i + 1) * H].astype(np.float32))[0])
            c = p.get_confidence()
            end = (i + 1) * H / sr
            if end * sr >= N:
                rows.append([end, v if (v > 0 and c >= gate) else None])
        tick("aubio_" + method, t0)
        r["aubio_" + method] = rows

    # CREPE (full model) at its native 16 kHz, 10 ms hop, 1024-sample frames
    t0 = time.perf_counter()
    x16 = resample_poly(x, 16000, sr).astype(np.float32)
    audio = torch.tensor(x16)[None]
    f, per = torchcrepe.predict(audio, 16000, hop_length=160, fmin=50, fmax=1500, model="full",
                                decoder=torchcrepe.decode.weighted_argmax, return_periodicity=True,
                                batch_size=1024, device="cpu", pad=False)
    tick("crepe", t0)
    f, per = f[0].numpy(), per[0].numpy()
    r["crepe"] = [[(i * 160 + 1024) / 16000, float(v) if pv >= 0.5 else None]
                  for i, (v, pv) in enumerate(zip(f, per))]
    res[e["name"]] = r
    print(e["name"], flush=True)

json.dump(res, open(os.path.join(D, "refs.json"), "w"))
print({k: round(v, 2) for k, v in timing.items()})
