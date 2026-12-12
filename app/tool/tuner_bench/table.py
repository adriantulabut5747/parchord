"""Median cents error per test group: tuner before (OLD json) and now, against the references."""
import json, math, os, sys
import numpy as np
D = sys.argv[1] if len(sys.argv) > 1 else "sig"
man=json.load(open(os.path.join(D, "manifest.json")))
refs=json.load(open(os.path.join(D, "refs.json"))); pit=json.load(open(os.path.join(D, "pitchy.json")))
OLD = sys.argv[2] if len(sys.argv) > 2 else os.path.join(D, "parchord.json")
cur=json.load(open(os.path.join(D, "parchord.json"))); orig=json.load(open(OLD))
def rows(n,m):
    if m=="old_tuner": return orig[n]["tuner"]
    if m=="new_tuner": return cur[n]["tuner"]
    if m=="old_yin": return [[t,f] for t,f,c in orig[n]["yin"]]
    if m=="new_yin": return [[t,f] for t,f,c in cur[n]["yin"]]
    if m=="pitchy": return pit[n]["pitchy"]
    return refs[n][m]
M=["old_tuner","new_tuner","new_yin","aubio_yin","pitchy","crepe","librosa_pyin"]
groups={}
for e in man: groups.setdefault(e["group"],[]).append(e)
print("| test | "+" | ".join(M)+" |")
for g,es in groups.items():
    cells=[]
    for m in M:
        errs=[];fp=[];tot=0;got=0
        for e in es:
            r=rows(e["name"],m)
            if e["f0"]==0: fp+= [f is not None for t,f in r]; continue
            st=e["onset"]+(0.1 if g=="sine" else 0.3)
            for t,f in r:
                if t>=st:
                    tot+=1
                    if f: got+=1; errs.append(abs(1200*math.log2(f/e["f0"])))
        if fp: cells.append(f"{100*np.mean(fp):.0f}% false"); continue
        cells.append(f"{np.median(errs):.1f} ({100*got/tot:.0f}%)" if errs else "none")
    print(f"| {g} | "+" | ".join(cells)+" |")
for n in ["quiet room","white noise","pluck E2","pluck E4"]:
    print(n, "us/call old", round(orig[n]["us_per_call"]), "new", round(cur[n]["us_per_call"]))
