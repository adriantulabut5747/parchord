import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/pitch/notes.dart';

void main() {
  test('A4 is 440 Hz and MIDI 69', () {
    expect(frequencyFromMidi(69), closeTo(440, 1e-9));
    expect(midiFromFrequency(440), closeTo(69, 1e-9));
  });

  test('standard tuning frequencies', () {
    final hz = Tunings.standard.strings.map((n) => n.frequency()).toList();
    const expected = [82.41, 110.0, 146.83, 196.0, 246.94, 329.63];
    for (var i = 0; i < 6; i++) {
      expect(hz[i], closeTo(expected[i], 0.01));
    }
    expect(Tunings.standard.summary, 'E A D G B E');
    expect(Tunings.standard.strings.first.label, 'E2');
  });

  test('flat names in half step down', () {
    expect(Tunings.halfStepDown.summary, 'E♭ A♭ D♭ G♭ B♭ E♭');
  });

  test('cents', () {
    expect(centsBetween(445, 440), closeTo(19.56, 0.01));
    expect(centsBetween(435, 440), closeTo(-19.78, 0.01));
  });

  test('closest string', () {
    expect(Tunings.standard.closestString(84), 0);
    expect(Tunings.standard.closestString(108), 1);
    expect(Tunings.standard.closestString(240), 4);
    expect(Tunings.standard.closestString(330), 5);
  });

  test('reference pitch moves every note', () {
    expect(const Note(69).frequency(a4: 442), closeTo(442, 1e-9));
    expect(nearestNote(261.63).label, 'C4');
  });
}
