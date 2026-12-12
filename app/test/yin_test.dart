import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/pitch/notes.dart';
import 'package:parchord/pitch/yin.dart';

import 'signals.dart';

void main() {
  final yin = Yin(sampleRate: 44100, bufferSize: 2048);

  group('Yin', () {
    for (final note in Tunings.standard.strings) {
      final f = note.frequency();
      for (final offset in [-30.0, -7.0, 0.0, 4.0, 25.0]) {
        test('finds ${note.label} ${offset >= 0 ? '+' : ''}$offset cents', () {
          final target = detune(f, offset);
          final result = yin.detect(pluck(target, noise: 0.003))!;
          expect(centsBetween(result.frequency, target).abs(), lessThan(1.0));
          expect(result.clarity, greaterThan(0.8));
        });
      }
    }

    test('low E with a loud second harmonic is not read an octave up', () {
      final f = Tunings.standard.strings.first.frequency();
      final result = yin.detect(pluck(f, harmonics: const [0.5, 1, 0.7, 0.4]))!;
      expect(centsBetween(result.frequency, f).abs(), lessThan(1.5));
    });

    test('drop D low string', () {
      final f = Tunings.dropD.strings.first.frequency();
      final result = yin.detect(pluck(f))!;
      expect(centsBetween(result.frequency, f).abs(), lessThan(1.5));
    });

    // Regressions found by comparing against reference detectors
    // (tool/tuner_bench_test.dart). Before the fixes, these read low E about
    // a third of a semitone sharp, missed a soft pluck, and showed mains hum
    // as a note.
    test('a noisy low E is not read sharp', () {
      final f = Tunings.standard.strings.first.frequency();
      for (var seed = 1; seed <= 8; seed++) {
        final result = yin.detect(pluck(f, noise: 0.025, seed: seed))!;
        expect(centsBetween(result.frequency, f).abs(), lessThan(8), reason: 'seed $seed');
      }
    });

    test('a soft pluck around -53 dBFS still reads', () {
      final f = Tunings.standard.strings.first.frequency();
      final result = yin.detect(pluck(f, gain: 0.012))!;
      expect(centsBetween(result.frequency, f).abs(), lessThan(1.0));
    });

    test('60 Hz mains hum is not read as a note', () {
      final hum = Float32List(2048);
      for (var i = 0; i < hum.length; i++) {
        final t = i / 44100;
        hum[i] = 0.05 * math.sin(2 * math.pi * 60 * t) + 0.02 * math.sin(2 * math.pi * 120 * t + 1);
      }
      expect(yin.detect(hum), isNull);
    });

    test('drop C with A4 at 430 Hz, half a semitone flat, still reads', () {
      final f = detune(frequencyFromMidi(36, a4: 430), -45);
      final result = yin.detect(pluck(f))!;
      expect(centsBetween(result.frequency, f).abs(), lessThan(1.5));
    });

    test('silence returns null', () {
      expect(yin.detect(Float32List(2048)), isNull);
    });

    test('white noise is not mistaken for a note', () {
      final noise = pluck(100, harmonics: const [0], noise: 0.4);
      final result = yin.detect(noise);
      expect(result == null || result.clarity < 0.8, isTrue);
    });
  });
}
