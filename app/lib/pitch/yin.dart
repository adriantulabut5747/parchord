import 'dart:math' as math;
import 'dart:typed_data';

/// One pitch estimate from [Yin.detect].
class PitchEstimate {
  const PitchEstimate({required this.frequency, required this.clarity, required this.rms});

  /// Fundamental frequency in Hz.
  final double frequency;

  /// How periodic the signal looked, from 0 (noise) to 1 (a clean tone).
  final double clarity;

  /// Loudness of the buffer as root mean square, 0 to 1.
  final double rms;
}

/// YIN pitch detection (de Cheveigné and Kawahara, 2002), tuned for single
/// guitar strings.
///
/// The detector keeps its scratch buffers between calls, so make one per
/// stream and reuse it. Every call works on one buffer of mono samples in the
/// range -1 to 1.
class Yin {
  Yin({
    required this.sampleRate,
    required this.bufferSize,
    this.threshold = 0.15,
    this.minFrequency = 60,
    this.maxFrequency = 1400,
    this.silenceRms = 0.008,
  }) : _tauMin = math.max(2, (sampleRate / maxFrequency).floor()),
       _tauMax = math.min(bufferSize ~/ 2, (sampleRate / minFrequency).ceil()) {
    _window = bufferSize - _tauMax;
    _diff = Float64List(_tauMax + 1);
  }

  final int sampleRate;
  final int bufferSize;

  /// The absolute threshold from step 4 of the paper. Lower is stricter.
  final double threshold;
  final double minFrequency;
  final double maxFrequency;

  /// Buffers quieter than this are treated as silence and skipped.
  final double silenceRms;

  final int _tauMin;
  final int _tauMax;
  late final int _window;
  late final Float64List _diff;

  /// Returns the pitch of [buffer], or null when it's silent or not periodic.
  ///
  /// [buffer] must hold at least [bufferSize] samples; only the first
  /// [bufferSize] are read.
  PitchEstimate? detect(Float32List buffer) {
    assert(buffer.length >= bufferSize);

    var sumSquares = 0.0;
    for (var i = 0; i < bufferSize; i++) {
      final s = buffer[i];
      sumSquares += s * s;
    }
    final rms = math.sqrt(sumSquares / bufferSize);
    if (rms < silenceRms) return null;

    // Step 2: difference function.
    final diff = _diff;
    final w = _window;
    diff[0] = 0;
    for (var tau = 1; tau <= _tauMax; tau++) {
      var sum = 0.0;
      for (var j = 0; j < w; j++) {
        final d = buffer[j] - buffer[j + tau];
        sum += d * d;
      }
      diff[tau] = sum;
    }

    // Step 3: cumulative mean normalized difference.
    diff[0] = 1;
    var running = 0.0;
    for (var tau = 1; tau <= _tauMax; tau++) {
      running += diff[tau];
      diff[tau] = running == 0 ? 1 : diff[tau] * tau / running;
    }

    // Step 4: first dip under the threshold, then walk down to its minimum.
    var tauEstimate = -1;
    for (var tau = _tauMin; tau <= _tauMax; tau++) {
      if (diff[tau] < threshold) {
        while (tau + 1 <= _tauMax && diff[tau + 1] < diff[tau]) {
          tau++;
        }
        tauEstimate = tau;
        break;
      }
    }
    if (tauEstimate < 0) return null;

    // Step 5: parabolic interpolation around the dip.
    final betterTau = _parabolic(tauEstimate);
    final frequency = sampleRate / betterTau;
    if (frequency < minFrequency || frequency > maxFrequency) return null;

    final clarity = (1 - diff[tauEstimate]).clamp(0.0, 1.0);
    return PitchEstimate(frequency: frequency, clarity: clarity, rms: rms);
  }

  double _parabolic(int tau) {
    if (tau <= 1 || tau >= _tauMax) return tau.toDouble();
    final s0 = _diff[tau - 1];
    final s1 = _diff[tau];
    final s2 = _diff[tau + 1];
    final denom = 2 * (2 * s1 - s2 - s0);
    if (denom == 0) return tau.toDouble();
    return tau + (s2 - s0) / denom;
  }
}
