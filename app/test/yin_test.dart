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
