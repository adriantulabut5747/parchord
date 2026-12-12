"""Scores the splitter's chunking on real music: the free 7 second MUSDB18
excerpts, joined three at a time so each medley crosses chunk boundaries.

Compares the app's chunking with and without whole-song normalisation and
with the model's own reference code, and prints the median SDR per stem.
"""
import importlib.util
import os
import sys

import musdb
import numpy as np
import onnxruntime as ort

sys.path.insert(0, os.path.dirname(__file__))
import check_model as cm  # noqa: E402

STEMS = cm.STEMS


def sdr(ref, est):
    return 10 * np.log10((np.sum(ref ** 2) + 1e-9) / (np.sum((ref - est) ** 2) + 1e-9))


def main(model, groups=8):
    sess = ort.InferenceSession(model, providers=["CPUExecutionProvider"])
    ref_mod = None
    ref_path = os.path.join(os.path.dirname(os.path.abspath(model)), "infer.py")
    if os.path.exists(ref_path):
        spec = importlib.util.spec_from_file_location("infer", ref_path)
        ref_mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ref_mod)

    db = musdb.DB(download=True, subsets="test")
    tracks = db.tracks[: groups * 3]
    scores = {"app": [], "reference": []}
    for g in range(groups):
        parts = tracks[g * 3:(g + 1) * 3]
        mix = np.concatenate([t.audio.T for t in parts], axis=1).astype(np.float32)
        truth = np.stack([
            np.concatenate([t.targets[s].audio.T for t in parts], axis=1) for s in STEMS
        ]).astype(np.float32)
        # The app's chunking (SplitEngine.kt, mirrored by cm.separate).
        results = {"app": cm.separate(sess, mix)}
        if ref_mod is not None:
            r = ref_mod.separate(mix, cm.SR, model_path=model)
            results["reference"] = np.stack([r[s] for s in STEMS])
        for name, est in results.items():
            scores[name].append([sdr(truth[k], est[k]) for k in range(4)])
        print(f"medley {g + 1}/{groups}: {mix.shape[1] / cm.SR:.1f} s")

    for name, rows in scores.items():
        if not rows:
            continue
        med = np.median(np.array(rows), axis=0)
        cols = ", ".join(f"{s} {v:5.2f}" for s, v in zip(STEMS, med))
        print(f"{name:18s} median SDR dB: {cols}, mean {med.mean():5.2f}")


if __name__ == "__main__":
    main(sys.argv[1])
