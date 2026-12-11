import 'dart:math' as math;

const List<String> _sharpNames = [
  'C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B', //
];
const List<String> _flatNames = [
  'C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B', //
];

double _log2(double x) => math.log(x) / math.ln2;

/// MIDI note number (A4 = 69) for [frequency], as a fraction.
double midiFromFrequency(double frequency, {double a4 = 440}) => 69 + 12 * _log2(frequency / a4);

/// Frequency in Hz of the MIDI note [midi].
double frequencyFromMidi(num midi, {double a4 = 440}) =>
    a4 * math.pow(2, (midi - 69) / 12).toDouble();

/// How far [frequency] is from [target], in cents. Negative is flat.
double centsBetween(double frequency, double target) => 1200 * _log2(frequency / target);

/// A named note, such as E2 or B♭3.
class Note {
  const Note(this.midi, {this.preferFlats = false});

  final int midi;
  final bool preferFlats;

  String get name => (preferFlats ? _flatNames : _sharpNames)[midi % 12];
  int get octave => midi ~/ 12 - 1;
  String get label => '$name$octave';

  double frequency({double a4 = 440}) => frequencyFromMidi(midi, a4: a4);

  @override
  bool operator ==(Object other) =>
      other is Note && other.midi == midi && other.preferFlats == preferFlats;

  @override
  int get hashCode => Object.hash(midi, preferFlats);

  @override
  String toString() => label;
}

/// The nearest note to [frequency] in equal temperament.
Note nearestNote(double frequency, {double a4 = 440}) =>
    Note(midiFromFrequency(frequency, a4: a4).round());

/// A guitar tuning, lowest string first.
class Tuning {
  const Tuning(this.id, this.name, this.strings);

  final String id;
  final String name;
  final List<Note> strings;

  /// The string names, such as "E A D G B E".
  String get summary => strings.map((n) => n.name).join(' ');

  /// Index of the string whose note is closest to [frequency].
  int closestString(double frequency, {double a4 = 440}) {
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < strings.length; i++) {
      final d = centsBetween(frequency, strings[i].frequency(a4: a4)).abs();
      if (d < bestDistance) {
        bestDistance = d;
        best = i;
      }
    }
    return best;
  }
}

class Tunings {
  static const standard = Tuning('standard', 'Standard', [
    Note(40), Note(45), Note(50), Note(55), Note(59), Note(64), //
  ]);
  static const dropD = Tuning('drop-d', 'Drop D', [
    Note(38), Note(45), Note(50), Note(55), Note(59), Note(64), //
  ]);
  static const halfStepDown = Tuning('half-step-down', 'Half step down', [
    Note(39, preferFlats: true),
    Note(44, preferFlats: true),
    Note(49, preferFlats: true),
    Note(54, preferFlats: true),
    Note(58, preferFlats: true),
    Note(63, preferFlats: true),
  ]);
  static const openG = Tuning('open-g', 'Open G', [
    Note(38), Note(43), Note(50), Note(55), Note(59), Note(62), //
  ]);

  static const wholeStepDown = Tuning('whole-step-down', 'Whole step down', [
    Note(38), Note(43), Note(48), Note(53), Note(57), Note(62), //
  ]);
  static const dropC = Tuning('drop-c', 'Drop C', [
    Note(36), Note(43), Note(48), Note(53), Note(57), Note(62), //
  ]);
  static const openD = Tuning('open-d', 'Open D', [
    Note(38), Note(45), Note(50), Note(54), Note(57), Note(62), //
  ]);
  static const openE = Tuning('open-e', 'Open E', [
    Note(40), Note(47), Note(52), Note(56), Note(59), Note(64), //
  ]);
  static const openC = Tuning('open-c', 'Open C', [
    Note(36), Note(43), Note(48), Note(55), Note(60), Note(64), //
  ]);
  static const dadgad = Tuning('dadgad', 'DADGAD', [
    Note(38), Note(45), Note(50), Note(55), Note(57), Note(62), //
  ]);

  /// Standard, lowered and dropped tunings.
  static const everyday = [standard, dropD, halfStepDown, wholeStepDown, dropC];

  /// Open and modal tunings, for slide and fingerstyle.
  static const open = [openG, openD, openE, openC, dadgad];

  static const all = [...everyday, ...open];
}
