import 'dart:math' as math;
import 'dart:typed_data';

/// A plucked-string-like tone: a fundamental plus decaying harmonics.
Float32List pluck(
  double frequency, {
  int length = 2048,
  int sampleRate = 44100,
  List<double> harmonics = const [1, 0.6, 0.4, 0.25, 0.15],
  double gain = 0.3,
  double noise = 0.0,
  int seed = 1,
  int offset = 0,
  int? noiseSeed,
}) {
  final rnd = math.Random(seed);
  final noiseRnd = math.Random(noiseSeed ?? seed + 7919);
  final phases = [for (final _ in harmonics) rnd.nextDouble() * 2 * math.pi];
  final out = Float32List(length);
  for (var i = 0; i < length; i++) {
    final t = (i + offset) / sampleRate;
    var s = 0.0;
    for (var h = 0; h < harmonics.length; h++) {
      s += harmonics[h] * math.sin(2 * math.pi * frequency * (h + 1) * t + phases[h]);
    }
    out[i] =
        gain * s / harmonics.length + (noise == 0 ? 0 : noise * (noiseRnd.nextDouble() * 2 - 1));
  }
  return out;
}

double detune(double frequency, double cents) => frequency * math.pow(2, cents / 1200).toDouble();
