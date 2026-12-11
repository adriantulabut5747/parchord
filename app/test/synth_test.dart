import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/audio/synth.dart';
import 'package:parchord/pitch/notes.dart';
import 'package:parchord/pitch/yin.dart';

void main() {
  final synth = Synth();

  for (final midi in [40, 45, 50, 55, 59, 64, 69]) {
    test('a plucked ${Note(midi).label} sounds in tune', () {
      final sound = synth.pluck(midi);
      final yin = Yin(sampleRate: 44100, bufferSize: 2048);
      final hz = yin.detect(sound.sublist(8000, 8000 + 2048))?.frequency;
      expect(hz, isNotNull);
      final cents = centsBetween(hz!, frequencyFromMidi(midi));
      expect(cents.abs(), lessThan(3), reason: 'off by $cents cents');
    });
  }

  test('strums stay inside -1..1 and fade out', () {
    final s = synth.strum([40, 47, 52, 56, 59, 64]);
    expect(s.every((v) => v.abs() <= 1), isTrue);
    expect(s.last.abs(), lessThan(0.001));
  });

  test('a bar of 4 at 120 bpm lasts two seconds and accents the one', () {
    final bar = synth.bar(bpm: 120, beats: 4);
    expect(bar.length, 88200);
    double peak(int from) =>
        bar.sublist(from, from + 2000).map((v) => v.abs()).reduce((a, b) => a > b ? a : b);
    expect(peak(0), greaterThan(peak(22050)));
  });
}
