"""Checks the HT-Demucs ONNX model that the parchord splitter downloads.

Runs the same chunking the app's Kotlin engine uses (SplitEngine.kt) on a
made-up 20 second song, compares it with the model's own reference code
(infer.py) when that file is next to the model, and prints the timing.
"""
import importlib.util
import os
import sys
import time

import numpy as np
import onnxruntime as ort

SR = 44100
SEG = 343980            # 7.8 s, fixed by the model's input shape
OVERLAP = 0.25
STEMS = ["drums", "bass", "other", "vocals"]


def weight_window(n):
    # Rises over the first quarter, flat, falls over the last quarter, like
    # SplitEngine.window() and the reference infer.py.
    overlap = int(n * OVERLAP)
    w = np.ones(n, np.float32)
    fade = np.linspace(0, 1, overlap, dtype=np.float32)
    w[:overlap] = fade
    w[-overlap:] = fade[::-1]
    return w


def separate(sess, mix):
    """mix: float32 (2, n). Returns (4, 2, n). Mirrors SplitEngine.kt."""
    n = mix.shape[1]
    # No whole-song normalisation (SplitEngine.NORMALISE is false).
    mean, std = 0.0, 1.0
    x = mix
    stride = int(SEG * (1 - OVERLAP))
    out = np.zeros((4, 2, n), np.float32)
    total = np.zeros(n, np.float32)
    w = weight_window(SEG)
    start = 0
    while start < n:
        chunk = np.zeros((1, 2, SEG), np.float32)
        length = min(SEG, n - start)
        chunk[0, :, :length] = x[:, start:start + length]
        y = sess.run(["stems"], {"mix": chunk})[0][0]
        out[:, :, start:start + length] += y[:, :, :length] * w[:length]
        total[start:start + length] += w[:length]
        start += stride
    out /= np.maximum(total, 1e-8)
    return out * std + mean


def song(seconds=20.0, seed=0):
    rng = np.random.default_rng(seed)
    t = np.arange(int(SR * seconds)) / SR
    drums = np.zeros_like(t)
    for beat in np.arange(0, seconds, 0.5):
        i = int(beat * SR)
        k = np.arange(min(6000, len(t) - i)) / SR
        drums[i:i + len(k)] += np.sin(2 * np.pi * (50 + 120 * np.exp(-k * 30)) * k) * np.exp(-k * 18)
        if int(beat * 2) % 2:
            drums[i:i + len(k)] += rng.normal(0, 0.3, len(k)) * np.exp(-k * 40)
    bass = 0.4 * np.sign(np.sin(2 * np.pi * 55 * t)) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.5 * t))
    other = sum(0.12 * np.sin(2 * np.pi * f * t) for f in (220, 277.2, 329.6))
    vib = 440 * (1 + 0.01 * np.sin(2 * np.pi * 5 * t))
    phase = 2 * np.pi * np.cumsum(vib) / SR
    vocals = 0.25 * sum(np.sin(h * phase) / h for h in range(1, 8)) * (np.sin(2 * np.pi * 0.25 * t) > -0.3)
    srcs = np.stack([drums, bass, other, vocals]).astype(np.float32)
    srcs = np.stack([srcs, srcs], axis=1)  # stereo
    return srcs, srcs.sum(axis=0)


def main(model):
    sess = ort.InferenceSession(model, providers=["CPUExecutionProvider"])
    for i in sess.get_inputs():
        print("input", i.name, i.shape, i.type)
    for o in sess.get_outputs():
        print("output", o.name, o.shape, o.type)

    srcs, mix = song()
    peak = np.abs(mix).max()
    srcs, mix = srcs / peak * 0.8, mix / peak * 0.8
    t0 = time.time()
    stems = separate(sess, mix)
    dt = time.time() - t0
    secs = mix.shape[1] / SR
    print(f"separated {secs:.1f} s in {dt:.1f} s (real-time factor {dt / secs:.2f})")
    resid = np.abs(stems.sum(axis=0) - mix).max()
    print(f"sum of stems vs mix, max abs diff {resid:.4f}")
    for k, name in enumerate(STEMS):
        a, b = stems[k, 0], srcs[k, 0]
        corr = float(np.dot(a, b) / (np.linalg.norm(a) * np.linalg.norm(b) + 1e-9))
        sdr = 10 * np.log10(np.sum(b ** 2) / (np.sum((a - b) ** 2) + 1e-12))
        print(f"{name:7s} correlation with true part {corr:+.3f}, SDR {sdr:5.1f} dB")

    ref_path = os.path.join(os.path.dirname(os.path.abspath(model)), "infer.py")
    if os.path.exists(ref_path):
        spec = importlib.util.spec_from_file_location("infer", ref_path)
        infer = importlib.util.module_from_spec(spec)
        try:
            spec.loader.exec_module(infer)
            ref = infer.separate(mix, SR, model_path=model, providers=["CPUExecutionProvider"])
            ref = np.stack([ref[s] for s in STEMS])
            print(f"ours vs infer.py reference, max abs diff {np.abs(ref - stems).max():.5f}")
        except Exception as e:  # report and keep going; ours is still checked above
            print("infer.py reference failed:", repr(e))


if __name__ == "__main__":
    main(sys.argv[1])
