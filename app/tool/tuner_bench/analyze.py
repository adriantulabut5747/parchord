import json, math, os, sys
import numpy as np

D = sys.argv[1]
man = json.load(open(os.path.join(D, "manifest.json")))
ours = json.load(open(os.path.join(D, "parchord.json")))
refs = json.load(open(os.path.join(D, "refs.json")))
pit = json.load(open(os.path.join(D, "pitchy.json")))
METHODS = ["parchord_yin", "parchord_tuner", "librosa_pyin", "librosa_yin", "aubio_yin", "aubio_yinfft", "crepe", "pitchy"]
LOCK = 5.0  # cents


def rows_for(name, m):
    if m == "parchord_yin":
        return [[t, f] for t, f, c in ours[name]["yin"]]
    if m == "parchord_tuner":
        return ours[name]["tuner"]
    if m == "pitchy":
        return pit[name]["pitchy"]
    return refs[name][m]


def score(e, rows):
    f0, onset = e["f0"], e["onset"]
    if f0 == 0:
        return {"fp": np.mean([f is not None for t, f in rows])}
    start = onset + (0.1 if e["group"] == "sine" else 0.3)
    steady = [(t, f) for t, f in rows if t >= start]
    vals = [1200 * math.log2(f / f0) for t, f in steady if f]
    cover = len(vals) / max(1, len(steady))
    if not vals:
        return {"cover": 0, "med": None, "p95": None, "gross": None, "sd": None, "lock": None}
    a = np.abs(vals)
    after = [(t, f) for t, f in rows if t > onset]
    lock = None
    for i, (t, f) in enumerate(after):
        if f is None or abs(1200 * math.log2(f / f0)) > LOCK:
            continue
        window = [g for u, g in after[i:] if u <= t + 0.2]
        if all(g is not None and abs(1200 * math.log2(g / f0)) <= LOCK for g in window):
            lock = t - onset
            break
    good = [v for v in vals if abs(v) <= 50]
    return {"cover": cover, "med": float(np.median(a)), "p95": float(np.percentile(a, 95)),
            "gross": float(np.mean(a > 50)), "sd": float(np.std(good)) if len(good) > 1 else 0.0,
            "lock": lock}


table = {}
for e in man:
    for m in METHODS:
        table.setdefault(e["group"], {}).setdefault(m, []).append((e["name"], score(e, rows_for(e["name"], m))))

detail = "--detail" in sys.argv
for g, by in table.items():
    print(f"\n== {g}")
    for m, lst in by.items():
        ss = [s for _, s in lst]
        if "fp" in ss[0]:
            print(f"  {m:15s} frames with a (false) pitch: {np.mean([s['fp'] for s in ss])*100:5.1f}%")
            continue
        def agg(k, fn=np.mean):
            v = [s[k] for s in ss if s[k] is not None]
            return fn(v) if v else float("nan")
        locks = [s["lock"] for s in ss]
        nolock = sum(l is None for l in locks)
        print(f"  {m:15s} med|err| {agg('med', np.median):6.2f}c  p95 {agg('p95', np.max):7.1f}c  gross {agg('gross')*100:5.1f}%  "
              f"sd {agg('sd'):5.2f}c  cover {agg('cover')*100:5.1f}%  lock {agg('lock', np.median)*1000:5.0f}ms"
              + (f"  (never locked: {nolock})" if nolock else ""))
        if detail and m.startswith("parchord"):
            for n, s in lst:
                print(f"      {n:22s} {s}")
