/// Chord names, intervals and spelling, worked out from music theory rather
/// than looked up, so every root and type spells its notes correctly.
library;

const _letters = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
const _letterPc = [0, 2, 4, 5, 7, 9, 11];

/// A root the library offers, spelled the way players usually write it.
class Root {
  const Root(this.letter, this.accidental);

  /// Index into C D E F G A B.
  final int letter;

  /// −1 flat, 0 natural, +1 sharp.
  final int accidental;

  int get pc => (_letterPc[letter] + accidental) % 12;

  String get name => _letters[letter] + accidentalSymbol(accidental);

  /// The same pitch spelled the other way, such as D♭ for C♯.
  String? get enharmonic {
    if (accidental == 0) return null;
    final other = accidental > 0 ? (letter + 1) % 7 : (letter + 6) % 7;
    final acc = pc - _letterPc[other];
    final norm = ((acc + 6) % 12) - 6;
    return _letters[other] + accidentalSymbol(norm);
  }

  @override
  String toString() => name;
}

String accidentalSymbol(int acc) => switch (acc) {
  -2 => '♭♭',
  -1 => '♭',
  0 => '',
  1 => '♯',
  2 => '♯♯',
  _ => '?',
};

/// The twelve roots in the order a player reads them.
const roots = [
  Root(0, 0), // C
  Root(0, 1), // C♯
  Root(1, 0), // D
  Root(2, -1), // E♭
  Root(2, 0), // E
  Root(3, 0), // F
  Root(3, 1), // F♯
  Root(4, 0), // G
  Root(5, -1), // A♭
  Root(5, 0), // A
  Root(6, -1), // B♭
  Root(6, 0), // B
];

/// One note of a chord, counted from the root.
class Interval {
  const Interval(this.degree, this.semitones, this.label, {this.optional = false});

  /// 1 for the root, 3 for a third, 9 for a ninth and so on.
  final int degree;
  final int semitones;

  /// How players write it on a chord chart: R, ♭3, 5, ♭7, 9.
  final String label;

  /// Notes a guitar shape may leave out (usually the fifth).
  final bool optional;
}

const _r = Interval(1, 0, 'R');
const _min3 = Interval(3, 3, '♭3');
const _maj3 = Interval(3, 4, '3');
const _p5 = Interval(5, 7, '5', optional: true);
const _p5req = Interval(5, 7, '5');
const _d5 = Interval(5, 6, '♭5');
const _a5 = Interval(5, 8, '♯5');
const _b7 = Interval(7, 10, '♭7');
const _maj7 = Interval(7, 11, '7');
const _d7 = Interval(7, 9, '♭♭7');
const _maj2 = Interval(2, 2, '2');
const _p4 = Interval(4, 5, '4');
const _maj6 = Interval(6, 9, '6');
const _maj9 = Interval(9, 2, '9');

/// A chord type, such as minor seventh.
class Quality {
  const Quality(this.id, this.suffix, this.name, this.short, this.intervals, this.blurb);

  final String id;

  /// What follows the root in a chord name: '' for major, 'm7' for minor 7th.
  final String suffix;

  /// Spoken name, such as "minor seventh".
  final String name;

  /// Label on the type picker.
  final String short;
  final List<Interval> intervals;

  /// One line on how it sounds or where it's used.
  final String blurb;

  Set<int> get pitchClasses => {for (final i in intervals) i.semitones % 12};
}

abstract final class Qualities {
  static const major = Quality('maj', '', 'major', 'Major', [
    _r,
    _maj3,
    _p5,
  ], 'Bright and settled. The chord most songs come home to.');
  static const minor = Quality('min', 'm', 'minor', 'Minor', [
    _r,
    _min3,
    _p5,
  ], 'Darker and softer than major.');
  static const dom7 = Quality('7', '7', 'seventh', '7', [
    _r,
    _maj3,
    _p5,
    _b7,
  ], 'Bluesy, and pulls toward the chord a fifth below.');
  static const maj7 = Quality('maj7', 'maj7', 'major seventh', 'maj7', [
    _r,
    _maj3,
    _p5,
    _maj7,
  ], 'Dreamy and warm, all over jazz and soul.');
  static const min7 = Quality('m7', 'm7', 'minor seventh', 'm7', [
    _r,
    _min3,
    _p5,
    _b7,
  ], 'Mellow minor, easy to slide between.');
  static const sus2 = Quality('sus2', 'sus2', 'suspended second', 'sus2', [
    _r,
    _maj2,
    _p5req,
  ], 'Open and airy: no third, so neither happy nor sad.');
  static const sus4 = Quality('sus4', 'sus4', 'suspended fourth', 'sus4', [
    _r,
    _p4,
    _p5req,
  ], 'Leans, then wants to fall back to the major chord.');
  static const seven4 = Quality('7sus4', '7sus4', 'seventh suspended fourth', '7sus4', [
    _r,
    _p4,
    _p5,
    _b7,
  ], 'A seventh with the tension held open.');
  static const add9 = Quality('add9', 'add9', 'added ninth', 'add9', [
    _r,
    _maj3,
    _p5,
    _maj9,
  ], 'Major with a shimmer on top.');
  static const nine = Quality('9', '9', 'ninth', '9', [
    _r,
    _maj3,
    _p5,
    _b7,
    _maj9,
  ], 'Funky seventh with an extra colour note.');
  static const six = Quality('6', '6', 'sixth', '6', [
    _r,
    _maj3,
    _p5,
    _maj6,
  ], 'Sweet and old-fashioned, swing and surf.');
  static const min6 = Quality('m6', 'm6', 'minor sixth', 'm6', [
    _r,
    _min3,
    _p5,
    _maj6,
  ], 'Moody minor with a twist, film-noir territory.');
  static const dim = Quality('dim', 'dim', 'diminished', 'dim', [
    _r,
    _min3,
    _d5,
  ], 'Tense, a passing chord between two others.');
  static const dim7 = Quality('dim7', 'dim7', 'diminished seventh', 'dim7', [
    _r,
    _min3,
    _d5,
    _d7,
  ], 'Every note a minor third apart. Pure suspense.');
  static const halfDim = Quality('m7b5', 'm7♭5', 'half-diminished', 'm7♭5', [
    _r,
    _min3,
    _d5,
    _b7,
  ], 'The ii chord of a minor key.');
  static const aug = Quality('aug', 'aug', 'augmented', 'aug', [
    _r,
    _maj3,
    _a5,
  ], 'Stretched and restless, it wants to move.');
  static const power = Quality('5', '5', 'power chord', '5', [
    _r,
    _p5req,
  ], 'Root and fifth only. Made for distortion.');

  static const all = [
    major, minor, dom7, maj7, min7, sus2, sus4, seven4, add9, nine, six, min6, //
    dim, dim7, halfDim, aug, power,
  ];
}

/// A chord: a root and a type.
class Chord {
  const Chord(this.root, this.quality);

  final Root root;
  final Quality quality;

  String get symbol => root.name + quality.suffix;

  /// Spoken name, such as "C sharp minor seventh".
  String get spokenName {
    final r =
        _letters[root.letter] +
        switch (root.accidental) {
          -1 => ' flat',
          1 => ' sharp',
          _ => '',
        };
    return '$r ${quality.name}';
  }

  /// The chord's notes, spelled from the root: C E G B♭, not C E G A♯.
  List<String> get noteNames => [for (final i in quality.intervals) spell(i)];

  String spell(Interval i) {
    final letter = (root.letter + i.degree - 1) % 7;
    final natural = _letterPc[letter];
    final pc = (root.pc + i.semitones) % 12;
    final acc = ((pc - natural + 6) % 12) - 6;
    return _letters[letter] + accidentalSymbol(acc);
  }

  /// The interval a pitch class plays in this chord, if it belongs to it.
  Interval? intervalOf(int pc) {
    final rel = (pc - root.pc) % 12;
    for (final i in quality.intervals) {
      if (i.semitones % 12 == rel) return i;
    }
    return null;
  }

  /// The note name of pitch class [pc] as spelled in this chord.
  String nameOf(int pc) {
    final i = intervalOf(pc);
    return i == null ? '?' : spell(i);
  }
}
