import 'dart:math' as math;
import 'dart:typed_data';

/// Sounds made in code: a plucked steel string (Karplus-Strong, with a pick
/// position and a soft body) and a wooden metronome click.
class Synth {
  Synth({this.sampleRate = 44100, int seed = 5}) : _rng = math.Random(seed);

  final int sampleRate;
  final math.Random _rng;

  static double midiToHz(num midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

  /// One plucked string at [hz], mixed into [out] from [start].
  void _pluckInto(
    Float32List out,
    int start,
    double hz, {
    double gain = 1,
    double brightness = 0.6,
    double? maxSeconds,
  }) {
    // Delay line plus a two-point average (half a sample) plus an all-pass
    // for the fraction, so the string sounds exactly at [hz].
    final period = sampleRate / hz;
    var n = (period - 0.5).floor();
    var d = period - 0.5 - n;
    if (d < 0.1) {
      n -= 1;
      d += 1;
    }
    final c = (1 - d) / (1 + d);
    final line = Float64List(n);
    // Noise burst, low-passed by how bright the pick is.
    var prev = 0.0;
    for (var i = 0; i < n; i++) {
      final white = _rng.nextDouble() * 2 - 1;
      prev += (white - prev) * (0.25 + brightness * 0.7);
      line[i] = prev;
    }
    // Picking about a fifth of the way along the string notches some
    // harmonics, which is most of what makes it sound like a pick.
    final pickAt = (n * 0.18).round().clamp(1, n - 1);
    final excite = Float64List.fromList(line);
    for (var i = 0; i < n; i++) {
      line[i] = excite[i] - excite[(i + pickAt) % n] * 0.9;
    }
    // Low strings ring longer.
    final decay = 0.9965 + 0.003 * (1 - (hz / 1000).clamp(0.0, 1.0));
    var idx = 0;
    var xPrev = 0.0, apX = 0.0, apY = 0.0, body = 0.0;
    var length = out.length - start;
    if (maxSeconds != null) length = math.min(length, (maxSeconds * sampleRate).round());
    // A hand stops the string at the end of [maxSeconds].
    final damp = maxSeconds == null ? 0 : (0.05 * sampleRate).round();
    for (var i = 0; i < length; i++) {
      final x = line[idx];
      final lp = 0.5 * (x + xPrev) * decay;
      xPrev = x;
      final ap = c * lp + apX - c * apY;
      apX = lp;
      apY = ap;
      line[idx] = ap;
      idx++;
      if (idx == n) idx = 0;
      // A touch of body: a one-pole low-pass on the output.
      body += (x - body) * 0.6;
      var env = i < 40 ? i / 40 : 1.0;
      if (damp > 0 && length - i < damp) env *= (length - i) / damp;
      out[start + i] += body * gain * env;
    }
  }

  /// A chord strummed down (low string first) or up.
  ///
  /// [midi] has one entry per string, low E first; null strings don't sound.
  Float32List strum(List<int?> midi, {bool down = true, double seconds = 2.6, int spreadMs = 24}) {
    final out = Float32List((seconds * sampleRate).round());
    final strings = [
      for (var s = 0; s < midi.length; s++)
        if (midi[s] != null) s,
    ];
    final order = down ? strings : strings.reversed.toList();
    for (var k = 0; k < order.length; k++) {
      final s = order[k];
      final start = (k * spreadMs * sampleRate / 1000).round();
      // Later strings in a strum are hit a little softer.
      _pluckInto(out, start, midiToHz(midi[s]!), gain: 0.9 - k * 0.04, brightness: 0.55 + s * 0.05);
    }
    return _finish(out, 0.55);
  }

  /// Notes one after another, [gap] seconds apart, each ringing until the
  /// next one starts, like a scale picked on one hand.
  Float32List melody(List<int> midi, {double gap = 0.32, double tail = 1.6}) {
    final out = Float32List(((midi.length - 1) * gap * sampleRate + tail * sampleRate).round());
    for (var k = 0; k < midi.length; k++) {
      final last = k == midi.length - 1;
      _pluckInto(
        out,
        (k * gap * sampleRate).round(),
        midiToHz(midi[k]),
        brightness: 0.6,
        maxSeconds: last ? null : gap + 0.08,
      );
    }
    return _finish(out, 0.5);
  }

  /// A progression strummed in time: each chord gets [beatsPerChord] beats,
  /// strummed down on 1, down on 3 and up on the "and" of 3.
  ///
  /// With [loop], the sound is exactly the length of the progression and the
  /// last chord rings into the first, so it can play round and round.
  Float32List progression(
    List<List<int?>> chords, {
    required double bpm,
    int beatsPerChord = 4,
    bool loop = false,
  }) {
    final beat = 60 / bpm;
    final chordLen = beat * beatsPerChord;
    final out = Float32List(((chords.length * chordLen + 1.5) * sampleRate).round());
    for (var c = 0; c < chords.length; c++) {
      final t0 = c * chordLen;
      final hits = <(double, bool, double)>[
        (0, true, 1.0),
        if (beatsPerChord >= 3) (beat * 2, true, 0.8),
        if (beatsPerChord >= 4) (beat * 2.5, false, 0.6),
      ];
      for (var h = 0; h < hits.length; h++) {
        final (at, down, gain) = hits[h];
        final until = h + 1 < hits.length ? hits[h + 1].$1 : chordLen;
        final midi = chords[c];
        final strings = [
          for (var s = 0; s < midi.length; s++)
            if (midi[s] != null) s,
        ];
        final order = down ? strings : strings.reversed.toList();
        for (var k = 0; k < order.length; k++) {
          final s = order[k];
          final start = ((t0 + at) * sampleRate).round() + (k * 18 * sampleRate / 1000).round();
          _pluckInto(
            out,
            start,
            midiToHz(midi[s]!),
            gain: (0.9 - k * 0.04) * gain,
            brightness: 0.55 + s * 0.05,
            maxSeconds: !loop && c == chords.length - 1 && h == hits.length - 1
                ? 2.4
                : until - at + 0.03,
          );
        }
      }
    }
    if (!loop) return _finish(out, 0.55);
    // Fold the overhang back onto the start.
    final len = (chords.length * chordLen * sampleRate).round();
    final looped = Float32List(len);
    for (var i = 0; i < out.length; i++) {
      looped[i % len] += out[i];
    }
    return _finish(looped, 0.55, fadeOut: false);
  }

  /// One string, plucked.
  Float32List pluck(int midi, {double seconds = 2.2}) {
    final out = Float32List((seconds * sampleRate).round());
    _pluckInto(out, 0, midiToHz(midi), brightness: 0.6);
    return _finish(out, 0.5);
  }

  /// A wood-block click: a short noise strike ringing three body modes.
  /// [accent] is higher and louder, for the first beat of the bar.
  Float32List click({bool accent = false, double seconds = 0.07}) {
    final out = Float32List((seconds * sampleRate).round());
    final f0 = accent ? 1580.0 : 1080.0;
    const ratios = [1.0, 2.31, 3.87];
    const amps = [1.0, 0.42, 0.18];
    const decays = [62.0, 95.0, 150.0];
    for (var i = 0; i < out.length; i++) {
      final t = i / sampleRate;
      var v = 0.0;
      for (var k = 0; k < 3; k++) {
        v += math.sin(2 * math.pi * f0 * ratios[k] * t) * amps[k] * math.exp(-t * decays[k]);
      }
      // The strike itself: two milliseconds of noise.
      final strike = i < 90 ? (_rng.nextDouble() * 2 - 1) * (1 - i / 90) * 0.35 : 0.0;
      out[i] = (v * 0.62 + strike) * (accent ? 0.95 : 0.62);
    }
    return out;
  }

  /// One bar of clicks at [bpm], [beats] beats long. [levels] gives each
  /// beat 2 (accent), 1 (normal) or 0 (silent); without it, the beats in
  /// [accents] are accented. [subdivision] adds quieter clicks between
  /// beats (2 for eighths, 3 for triplets, 4 for sixteenths).
  Float32List bar({
    required double bpm,
    required int beats,
    int subdivision = 1,
    Set<int> accents = const {0},
    List<int>? levels,
  }) {
    final beatLen = 60 / bpm * sampleRate;
    final out = Float32List((beatLen * beats).round());
    final strong = click(accent: true);
    final weak = click();
    final soft = click(seconds: 0.04);
    for (var b = 0; b < beats; b++) {
      final level = levels != null ? levels[b] : (accents.contains(b) ? 2 : 1);
      for (var s = 0; s < subdivision; s++) {
        if (s == 0 && level == 0) continue;
        final at = (b * beatLen + s * beatLen / subdivision).round();
        final src = s > 0 ? soft : (level == 2 ? strong : weak);
        final g = s > 0 ? 0.4 : 1.0;
        for (var i = 0; i < src.length && at + i < out.length; i++) {
          out[at + i] += src[i] * g;
        }
      }
    }
    return out;
  }

  /// Normalises to [peak] and fades the tail so nothing clicks at the end.
  Float32List _finish(Float32List out, double peak, {bool fadeOut = true}) {
    var max = 0.0;
    for (final v in out) {
      if (v.abs() > max) max = v.abs();
    }
    final g = max == 0 ? 0 : peak / max;
    final fade = (sampleRate * 0.4).round();
    for (var i = 0; i < out.length; i++) {
      final tail = out.length - i;
      final f = fadeOut && tail < fade ? tail / fade : 1.0;
      // Gentle saturation, like a small amp.
      final v = out[i] * g;
      out[i] = (v / (1 + v.abs() * 0.3)) * f;
    }
    return out;
  }
}
