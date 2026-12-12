"""Generate tuner test signals with exactly known pitch.

Writes float32 little-endian .raw files and manifest.json into OUT.
"""
import json, math, os, sys
import numpy as np

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
manifest = []


def midi_f(m, a4=440.0):
    return a4 * 2 ** ((m - 69) / 12)


def cents(f, c):
    return f * 2 ** (c / 1200)


def string_pluck(f0, sr, dur=2.0, B=1e-4, pos=0.2, glide=6.0, seed=0, fund=1.0, nmax=40):
    """Additive model of a plucked steel string.

    Partial n sits at n*f0*sqrt(1+B n^2) (stiffness), with a pluck-position
    comb, faster decay for higher partials, an attack noise burst and a short
    sharp-to-true pitch glide like a real string settling. The true pitch is
    partial 1 once the glide has settled.
    """
    rng = np.random.default_rng(seed)
    t = np.arange(int(dur * sr)) / sr
    # glide: starts `glide` cents sharp, settles with 60 ms time constant
    gl = 2 ** ((glide * np.exp(-t / 0.06)) / 1200)
    phase_scale = np.cumsum(gl) / sr  # integral of glide factor
    out = np.zeros_like(t)
    for n in range(1, nmax + 1):
        fn = n * f0 * math.sqrt(1 + B * n * n)
        if fn > sr / 2 * 0.9:
            break
        amp = abs(math.sin(n * math.pi * pos)) / n
        if n == 1:
            amp *= fund
        decay = 1.2 + 0.9 * n  # 1/s
        ph = rng.uniform(0, 2 * math.pi)
        out += amp * np.exp(-decay * t) * np.sin(2 * math.pi * fn * phase_scale + ph)
    # attack: 15 ms of filtered noise
    burst = rng.normal(0, 1, len(t)) * np.exp(-t / 0.005)
    out += 0.3 * np.convolve(burst, np.ones(4) / 4, mode="same")
    out /= np.max(np.abs(out))
    return out * 0.5, f0 * math.sqrt(1 + B)


def add(name, x, f0, sr, group, onset=0.0):
    x = np.asarray(x, dtype=np.float32)
    path = os.path.join(OUT, name + ".raw")
    x.tofile(path)
    manifest.append(dict(name=name, f0=f0, sr=sr, group=group, onset=onset, n=len(x)))


def pad(x, sr, lead=0.25):
    return np.concatenate([np.zeros(int(lead * sr)), x]), lead


STD = [40, 45, 50, 55, 59, 64]
NAMES = {36: "C2", 38: "D2", 39: "Eb2", 40: "E2", 43: "G2", 45: "A2", 50: "D3", 55: "G3",
         59: "B3", 64: "E4", 69: "A4", 76: "E5", 81: "A5", 88: "E6"}

for sr in (44100, 48000):
    tag = "" if sr == 44100 else "@48k"
    rng = np.random.default_rng(1)
    # 1. Pure sines
    for m in STD + [76, 88]:
        f = midi_f(m)
        t = np.arange(int(1.5 * sr)) / sr
        add(f"sine {NAMES[m]}{tag}", 0.3 * np.sin(2 * math.pi * f * t + 0.3), f, sr, "sine")
    if sr != 44100:
        # 48 kHz: just the plucked open strings, enough to show the web rate
        for m in STD:
            x, f = string_pluck(midi_f(m), sr, seed=m)
            x, lead = pad(x, sr)
            add(f"pluck {NAMES[m]}{tag}", x, f, sr, "pluck48", lead)
        continue
    # 2. Plucked open strings, standard tuning
    for m in STD:
        x, f = string_pluck(midi_f(m), sr, seed=m)
        x, lead = pad(x, sr)
        add(f"pluck {NAMES[m]}", x, f, sr, "pluck", lead)
    # 3. Detuned plucks
    for m in (40, 50, 64):
        for c in (-25, -7, 7, 25):
            x, f = string_pluck(cents(midi_f(m), c), sr, seed=m + c)
            x, lead = pad(x, sr)
            add(f"pluck {NAMES[m]} {c:+d}c", x, f, sr, "detuned", lead)
    # 4. Weak fundamental (bridge pickup / small speaker style)
    for m in (38, 40, 45):
        x, f = string_pluck(midi_f(m), sr, seed=m, fund=0.15, pos=0.08)
        x, lead = pad(x, sr)
        add(f"weak-fund {NAMES[m]}", x, f, sr, "weakfund", lead)
    # 5. Alternate tunings, lowest strings, and A4 settings
    for m in (36, 38, 39, 43):
        x, f = string_pluck(midi_f(m), sr, seed=m)
        x, lead = pad(x, sr)
        add(f"pluck {NAMES[m]}", x, f, sr, "alt", lead)
    for a4 in (430, 432, 450):
        for m in (36, 40, 64):
            x, f = string_pluck(midi_f(m, a4), sr, seed=m + a4)
            x, lead = pad(x, sr)
            add(f"pluck {NAMES[m]} A{a4}", x, f, sr, "a4", lead)
    # 6. High frets
    for m in (69, 76, 81, 88):
        x, f = string_pluck(midi_f(m), sr, seed=m, B=3e-4)
        x, lead = pad(x, sr)
        add(f"pluck {NAMES[m]}", x, f, sr, "high", lead)
    # 7. Plucks in noise
    for m in (40, 55, 64):
        for snr in (20, 10):
            x, f = string_pluck(midi_f(m), sr, seed=m)
            p = np.mean(x[: int(0.5 * sr)] ** 2)
            noise = rng.normal(0, math.sqrt(p / 10 ** (snr / 10)), len(x))
            x, lead = pad(x + noise, sr)
            x[: int(lead * sr)] += rng.normal(0, math.sqrt(p / 10 ** (snr / 10)), int(lead * sr))
            add(f"pluck {NAMES[m]} SNR{snr}", x, f, sr, "noisy", lead)
    # 8. No note at all: should give nothing
    n = int(1.5 * sr)
    add("white noise", 0.2 * rng.normal(0, 1, n), 0, sr, "nonote")
    w = rng.normal(0, 1, n)
    pink = np.real(np.fft.irfft(np.fft.rfft(w) / np.maximum(1, np.sqrt(np.arange(n // 2 + 1)))))
    add("pink noise", 0.2 * pink / np.std(pink), 0, sr, "nonote")
    t = np.arange(n) / sr
    hum = 0.05 * np.sin(2 * math.pi * 50 * t) + 0.02 * np.sin(2 * math.pi * 150 * t) + 0.01 * rng.normal(0, 1, n)
    add("mains hum 50 Hz", hum, 0, sr, "nonote")
    # 8b. Quiet room: phone mic self-noise around -66 dBFS, mains hum, and
    # quiet plucks that fade into that floor
    floor = 0.0005
    add("quiet room", floor * rng.normal(0, 1, n), 0, sr, "nonote")
    hum60 = (0.01 * np.sin(2 * math.pi * 60 * t) + 0.004 * np.sin(2 * math.pi * 120 * t + 1)
             + 0.003 * np.sin(2 * math.pi * 180 * t + 2) + floor * rng.normal(0, 1, n))
    add("mains hum 60 Hz", hum60, 0, sr, "nonote")
    for m in (40, 45, 55, 64):
        x, f = string_pluck(midi_f(m), sr, dur=3.0, seed=m + 100)
        x = x * 0.06  # peaks near -30 dBFS: a soft pluck at arm's length
        x, lead = pad(x, sr)
        x = x + floor * rng.normal(0, 1, len(x))
        add(f"quiet pluck {NAMES[m]}", x, f, sr, "quiet", lead)
    # 9. String change: E2 rings, then A2 is plucked at 1.0 s
    a, _ = string_pluck(midi_f(40), sr, dur=1.0, seed=3)
    b, fb = string_pluck(midi_f(45), sr, dur=1.5, seed=4)
    add("change E2 to A2", np.concatenate([a * 0.6, b]), fb, sr, "change", 1.0)

with open(os.path.join(OUT, "manifest.json"), "w") as fh:
    json.dump(manifest, fh, indent=1)
print(len(manifest), "signals")
