# Tuner bench

Checks parchord's own pitch detector (`lib/pitch/yin.dart`) and tuner
(`lib/tuner/tuner_controller.dart`) against widely used pitch detectors on the
same audio: aubio's YIN, librosa's pYIN, CREPE (torchcrepe, full model) and
pitchy (McLeod pitch method, the usual choice for web tuners).

## Run it

From `app/`, with a Python venv and Node:

```
pip install numpy scipy librosa aubio torch torchcrepe   # torch: CPU wheel is enough
(cd tool/tuner_bench && npm install pitchy)
python tool/tuner_bench/gen.py /tmp/sig                   # 76 test signals, known pitch
BENCH_DIR=/tmp/sig flutter test tool/tuner_bench_test.dart
node tool/tuner_bench/pitchy_run.mjs /tmp/sig
python tool/tuner_bench/refs.py /tmp/sig                  # a few minutes; CREPE is slow
python tool/tuner_bench/analyze.py /tmp/sig               # full metrics per group
python tool/tuner_bench/table.py /tmp/sig OLD.json        # median cents table, old vs new
python tool/tuner_bench/dig.py /tmp/sig "pluck E2 SNR10"  # frame by frame for one signal
```

## Signals

All at 44.1 kHz, plus open strings at 48 kHz (the rate most browsers use).
Plucks are an additive model of a steel string: stiffness-stretched partials,
pluck-position comb, faster decay up the spectrum, an attack noise burst and a
6-cent sharp-to-true pitch glide. Groups: pure sines from E2 to E6; open
strings; ±7 and ±25 cent detuning; weak fundamental (like a small speaker or
bridge pickup); drop C/D, E♭ and G low strings; A4 at 430, 432 and 450 Hz;
high frets to E6; plucks in white noise at 20 and 10 dB SNR; soft plucks
fading into a phone mic's noise floor; no note (white, pink, quiet room, 50
and 60 Hz mains hum); and a string change from E2 to A2.

Real recordings (University of Iowa guitar samples, NSynth) weren't reachable
from the cloud machine this was built on, so they aren't in the set yet.

## Results (Dec 2026)

Median absolute error in cents, and in brackets the share of frames after the
attack where the detector gave a reading. Every detector analyses 2048 samples
every 1024, like the app, except CREPE (its own 1024 samples at 16 kHz, every
10 ms). "Tuner" is what the screen shows (median filter, smoothing, hold);
the others are single frames.

| Test | Tuner before | Tuner now | Our YIN now | aubio YIN | pitchy | CREPE | pYIN |
|---|---|---|---|---|---|---|---|
| Pure sines | 0.0 (100%) | 0.0 (100%) | 0.0 (100%) | 0.0 (100%) | 0.0 (100%) | 4.9 (100%) | 4.6 (100%) |
| Open strings | 0.2 (100%) | 0.1 (100%) | 0.1 (100%) | 0.2 (89%) | 0.1 (100%) | 4.4 (100%) | 4.6 (100%) |
| Detuned | 0.2 (100%) | 0.1 (100%) | 0.1 (100%) | 0.2 (89%) | 0.1 (100%) | 5.3 (100%) | 3.6 (100%) |
| Weak fundamental | 0.7 (100%) | 0.5 (100%) | 0.6 (67%) | 0.7 (51%) | 0.4 (100%) | 4.3 (100%) | 2.6 (100%) |
| Alternate tunings | 0.1 (100%) | 0.2 (100%) | 0.2 (100%) | 0.3 (88%) | 0.2 (100%) | 3.8 (100%) | 9.6 (100%) |
| A4 430/432/450 | 0.2 (100%) | 0.2 (100%) | 0.2 (100%) | 0.2 (91%) | 0.2 (100%) | 6.2 (100%) | 7.6 (100%) |
| High frets | 0.6 (100%) | 0.6 (100%) | 0.5 (100%) | 0.6 (90%) | 0.3 (100%) | 4.6 (100%) | 2.4 (100%) |
| Noisy room | 14.0 (86%) | 5.1 (81%) | 4.7 (17%) | 9.6 (22%) | 2.4 (13%) | 4.8 (67%) | 41.4 (93%) |
| Soft pluck | 9.4 (38%) | 1.4 (64%) | 2.2 (21%) | 1.6 (8%) | 2.3 (20%) | 4.2 (52%) | 74.6 (94%) |
| String change | 0.2 (100%) | 0.2 (100%) | 0.2 (100%) | 0.2 (100%) | 0.2 (100%) | 1.6 (100%) | 6.6 (100%) |
| 48 kHz strings | 0.2 (100%) | 0.1 (100%) | 0.1 (100%) | 0.2 (89%) | 0.1 (100%) | 4.4 (100%) | 4.6 (100%) |
| No note: false readings | 19% | 0% | 0% | 40% | 10% | 40% | 87% |

What changed after the first run: the dip search now covers the whole dip
(noise made it stop early and read sharp), the silence gate moved from -42 to
-56 dBFS (soft plucks were cut off while still settling), the tuner ignores
analyses under 0.9 clarity, and the lowest pitch went from 60 to 62 Hz so 60
Hz mains hum isn't shown as a note. Lock-on time (within 5 cents and staying
there) is unchanged: about 145 ms for a single frame, 240 ms on screen.
