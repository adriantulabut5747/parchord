import json, math, os, sys
import numpy as np
D = sys.argv[1]
names = sys.argv[2:]
man = {e["name"]: e for e in json.load(open(os.path.join(D, "manifest.json")))}
ours = json.load(open(os.path.join(D, "parchord.json")))
for n in names:
    e = man[n]
    x = np.fromfile(os.path.join(D, n + ".raw"), dtype=np.float32)
    print("==", n, e["f0"])
    tun = dict((round(t, 4), f) for t, f in ours[n]["tuner"])
    for t, f, c in ours[n]["yin"]:
        end = int(round(t * e["sr"]))
        rms = float(np.sqrt(np.mean(x[end - 2048:end] ** 2)))
        err = None if not f else 1200 * math.log2(f / e["f0"])
        tf = tun.get(round(t, 4))
        terr = None if not tf else 1200 * math.log2(tf / e["f0"])
        print(f"{t:5.2f} rms {rms:.4f} yin {'' if err is None else f'{err:8.1f}'} clar {'' if c is None else f'{c:.2f}'} tuner {'' if terr is None else f'{terr:7.1f}'}")
