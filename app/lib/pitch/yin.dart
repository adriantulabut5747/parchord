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
    this.minFrequency = 62,
    this.maxFrequency = 1400,
    this.silenceRms = 0.0015,
  }) : _tauMin = math.max(2, (sampleRate / maxFrequency).floor()),
       _tauMax = math.min(bufferSize ~/ 2, (sampleRate / minFrequency).ceil()) {
    _window = bufferSize - _tauMax;
    _diff = Float64List(_tauMax + 1);
  }

  final int sampleRate;
  final int bufferSize;

  /// The absolute threshold from step 4 of the paper. Lower is stricter.
  final double threshold;

  /// The lowest pitch looked for. The app's lowest note is C2 with A4 at
  /// 430 Hz, 63.9 Hz, so 62 Hz still reads it half a semitone flat while
  /// keeping 60 Hz mains hum from showing up as a note.
  final double minFrequency;
  final double maxFrequency;

  /// Buffers quieter than this are treated as silence and skipped.
  ///
  /// About -56 dBFS: below a quiet room's noise through a phone mic, but low
  /// enough that a soft pluck keeps reading as it rings out. The old -42 dBFS
  /// cut a soft pluck off after its first tenth of a second, while the string
  /// was still settling, so the held reading was a few cents sharp.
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

    // Steps 2 to 4, worked out together one lag at a time: the difference
    // function, its cumulative mean normalized form, and the lowest point of
    // the first dip under the threshold. Stopping once that dip is over gives
    // the same answer as filling the whole table first, but a high string's
    // short period means most lags are never computed, which matters on the
    // web where this runs on the same thread as drawing.
    //
    // The whole dip is searched, not just walked down until the next lag is
    // higher: in a noisy room the slope into the dip is bumpy, and stopping
    // at the first bump read a fading string sharp, by up to a quarter tone.
    final diff = _diff;
    final w = _window;
    diff[0] = 1;
    var running = 0.0;
    var tauEstimate = -1;
    double lagAt(int tau) {
      var sum = 0.0;
      for (var j = 0; j < w; j++) {
        final d = buffer[j] - buffer[j + tau];
        sum += d * d;
      }
      running += sum;
      final v = running == 0 ? 1.0 : sum * tau / running;
      diff[tau] = v;
      return v;
    }

    for (var tau = 1; tau <= _tauMax; tau++) {
      final v = lagAt(tau);
      if (tau >= _tauMin && v < threshold) {
        var best = tau;
        while (tau + 1 <= _tauMax && lagAt(tau + 1) < threshold) {
          tau++;
          if (diff[tau] < diff[best]) best = tau;
        }
        tauEstimate = best;
        break;
      }
    }
    // The search above always computed one lag past the dip (or stopped at
    // the last lag), which is all the interpolation below reads.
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
