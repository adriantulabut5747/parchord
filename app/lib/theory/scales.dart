// Scale steps and Roman numerals are named the way musicians write them.
// ignore_for_file: constant_identifier_names, non_constant_identifier_names

import '../chords/chord_theory.dart';
import '../chords/voicings.dart' show standardOpenMidi;

/// A scale: the notes it uses, counted up from its root.
class Scale {
  const Scale(this.id, this.name, this.intervals, this.blurb);

  final String id;
  final String name;
  final List<Interval> intervals;
  final String blurb;

  /// The scale's notes from [root], spelled with the right letters, so
  /// A major has C♯, F♯ and G♯ rather than D♭, G♭ and A♭.
  List<String> notesFrom(Root root) {
    final speller = Chord(root, Qualities.major);
    return [for (final i in intervals) speller.spell(i)];
  }

  /// The interval a pitch class plays in this scale from [root], or null.
  Interval? intervalOf(Root root, int pc) {
    final rel = (pc - root.pc) % 12;
    for (final i in intervals) {
      if (i.semitones == rel) return i;
    }
    return null;
  }

  String nameOf(Root root, int pc) {
    final i = intervalOf(root, pc);
    return i == null ? '?' : Chord(root, Qualities.major).spell(i);
  }
}

const _1 = Interval(1, 0, '1');
const _b2 = Interval(2, 1, '♭2');
const _2 = Interval(2, 2, '2');
const _b3 = Interval(3, 3, '♭3');
const _3 = Interval(3, 4, '3');
const _4 = Interval(4, 5, '4');
const _b5 = Interval(5, 6, '♭5');
const _5 = Interval(5, 7, '5');
const _b6 = Interval(6, 8, '♭6');
const _6 = Interval(6, 9, '6');
const _b7 = Interval(7, 10, '♭7');
const _7 = Interval(7, 11, '7');

class Scales {
  static const major = Scale('major', 'Major', [
    _1,
    _2,
    _3,
    _4,
    _5,
    _6,
    _7,
  ], 'Do re mi. The scale most melodies are built on.');
  static const minor = Scale('minor', 'Minor', [
    _1,
    _2,
    _b3,
    _4,
    _5,
    _b6,
    _b7,
  ], 'The natural minor: darker, and just as common.');
  static const majorPentatonic = Scale('major-pentatonic', 'Major pentatonic', [
    _1,
    _2,
    _3,
    _5,
    _6,
  ], 'Five notes with no wrong ones. Country and pop solos.');
  static const minorPentatonic = Scale('minor-pentatonic', 'Minor pentatonic', [
    _1,
    _b3,
    _4,
    _5,
    _b7,
  ], 'The first scale most guitarists learn. Rock and blues.');
  static const blues = Scale('blues', 'Blues', [
    _1,
    _b3,
    _4,
    _b5,
    _5,
    _b7,
  ], 'Minor pentatonic plus the flat five, the blue note.');
  static const dorian = Scale('dorian', 'Dorian', [
    _1,
    _2,
    _b3,
    _4,
    _5,
    _6,
    _b7,
  ], 'Minor with a bright sixth. Funk, jazz and Santana.');
  static const mixolydian = Scale('mixolydian', 'Mixolydian', [
    _1,
    _2,
    _3,
    _4,
    _5,
    _6,
    _b7,
  ], 'Major with a flat seventh. Classic rock and jam bands.');
  static const harmonicMinor = Scale('harmonic-minor', 'Harmonic minor', [
    _1,
    _2,
    _b3,
    _4,
    _5,
    _b6,
    _7,
  ], 'Minor with a raised seventh, for that pull home.');
  static const phrygian = Scale('phrygian', 'Phrygian', [
    _1,
    _b2,
    _b3,
    _4,
    _5,
    _b6,
    _b7,
  ], 'Minor with a flat second. Flamenco and metal.');

  static const all = [
    major,
    minor,
    majorPentatonic,
    minorPentatonic,
    blues,
    dorian,
    mixolydian,
    harmonicMinor,
    phrygian,
  ];
}

/// A spot on the neck in standard tuning: string 0 is low E.
class NeckSpot {
  const NeckSpot(this.string, this.fret);

  final int string;
  final int fret;

  int get midi => standardOpenMidi[string] + fret;

  @override
  bool operator ==(Object other) =>
      other is NeckSpot && other.string == string && other.fret == fret;

  @override
  int get hashCode => Object.hash(string, fret);

  @override
  String toString() => 'NeckSpot($string, $fret)';
}

/// How many frets the scale screen shows after the nut.
const neckFrets = 15;

/// The fret of the root on the low E string, from 0 to 11.
int rootFretOnLowE(Root root) => (root.pc - standardOpenMidi[0]) % 12;

/// The frets of the box: one hand position starting a fret below the root on
/// the low E string, so the first finger has the note below the root.
({int from, int to}) boxFrets(Root root) {
  final f = rootFretOnLowE(root);
  return (from: f == 0 ? 0 : f - 1, to: f == 0 ? 4 : f + 3);
}

/// The scale in one position, from the root on the low E string up to the
/// highest note in reach on the high E string, each note once and on the
/// lowest string that has it in the box. This is how a scale is practised:
/// up the box and back down.
List<NeckSpot> scaleBox(Scale scale, Root root) {
  final box = boxFrets(root);
  final start = standardOpenMidi[0] + rootFretOnLowE(root);
  final seen = <int>{};
  final spots = <NeckSpot>[];
  for (var s = 0; s < 6; s++) {
    for (var f = box.from; f <= box.to; f++) {
      final spot = NeckSpot(s, f);
      final midi = spot.midi;
      if (midi < start || seen.contains(midi)) continue;
      if (scale.intervalOf(root, midi % 12) == null) continue;
      seen.add(midi);
      spots.add(spot);
    }
  }
  spots.sort((a, b) => a.midi.compareTo(b.midi));
  return spots;
}

/// One chord of a progression, as a step of the key.
class ProgressionStep {
  const ProgressionStep(this.numeral, this.semitones, this.quality);

  /// Roman numeral, such as "IV" or "vi".
  final String numeral;
  final int semitones;
  final Quality quality;

  Chord inKey(Root key) {
    // Spell the chord's root from the key, so F major's IV is B♭ and B
    // major's iii is D♯m. Double sharps and flats fall back to the plain
    // spelling.
    final letter = (key.letter + _degreeOf(numeral) - 1) % 7;
    final pc = (key.pc + semitones) % 12;
    final acc = ((pc - const [0, 2, 4, 5, 7, 9, 11][letter] + 6) % 12) - 6;
    final root = acc.abs() <= 1 ? Root(letter, acc) : roots.firstWhere((r) => r.pc == pc);
    return Chord(root, quality);
  }

  static int _degreeOf(String numeral) {
    final n = numeral.replaceAll(RegExp(r'[^ivIV]'), '').toUpperCase();
    return const {'I': 1, 'II': 2, 'III': 3, 'IV': 4, 'V': 5, 'VI': 6, 'VII': 7}[n] ?? 1;
  }
}

/// A chord progression that turns up in thousands of songs. Progressions
/// are common patterns, not anyone's song, so there's nothing to license.
class Progression {
  const Progression(this.id, this.name, this.minor, this.steps, this.blurb);

  final String id;
  final String name;

  /// Whether it's thought of in a minor key.
  final bool minor;
  final List<ProgressionStep> steps;
  final String blurb;

  String get numerals => steps.map((s) => s.numeral).join(' – ');

  List<Chord> inKey(Root key) => [for (final s in steps) s.inKey(key)];
}

const _I = ProgressionStep('I', 0, Qualities.major);
const _ii = ProgressionStep('ii', 2, Qualities.minor);
const _iii = ProgressionStep('iii', 4, Qualities.minor);
const _IV = ProgressionStep('IV', 5, Qualities.major);
const _V = ProgressionStep('V', 7, Qualities.major);
const _vi = ProgressionStep('vi', 9, Qualities.minor);
const _i = ProgressionStep('i', 0, Qualities.minor);
const _iv = ProgressionStep('iv', 5, Qualities.minor);
const _v = ProgressionStep('v', 7, Qualities.minor);
const _bIII = ProgressionStep('♭III', 3, Qualities.major);
const _bVI = ProgressionStep('♭VI', 8, Qualities.major);
const _bVII = ProgressionStep('♭VII', 10, Qualities.major);
const _I7 = ProgressionStep('I7', 0, Qualities.dom7);
const _IV7 = ProgressionStep('IV7', 5, Qualities.dom7);
const _V7 = ProgressionStep('V7', 7, Qualities.dom7);
const _ii7 = ProgressionStep('ii7', 2, Qualities.min7);
const _Imaj7 = ProgressionStep('Imaj7', 0, Qualities.maj7);

class Progressions {
  static const all = [
    Progression('pop', 'The pop four', false, [
      _I,
      _V,
      _vi,
      _IV,
    ], 'Four chords behind a huge share of the charts.'),
    Progression('three', 'Three chords', false, [
      _I,
      _IV,
      _V,
      _I,
    ], 'Folk, punk and early rock and roll.'),
    Progression('doowop', 'Doo-wop', false, [_I, _vi, _IV, _V], 'The fifties ballad changes.'),
    Progression('sad', 'Sensitive', false, [
      _vi,
      _IV,
      _I,
      _V,
    ], 'The pop four started on the minor chord.'),
    Progression('jazz', 'Two five one', false, [
      _ii7,
      _V7,
      _Imaj7,
      _Imaj7,
    ], 'The turnaround at the heart of jazz.'),
    Progression('circle', 'Round the circle', false, [
      _vi,
      _ii,
      _V,
      _I,
    ], 'Down by fifths, landing home on the last chord.'),
    Progression('canon', 'Canon', false, [
      _I,
      _V,
      _vi,
      _iii,
      _IV,
      _I,
      _IV,
      _V,
    ], 'Eight chords stepping down, from a 300-year-old canon.'),
    Progression('blues', 'Twelve-bar blues', false, [
      _I7,
      _I7,
      _I7,
      _I7,
      _IV7,
      _IV7,
      _I7,
      _I7,
      _V7,
      _IV7,
      _I7,
      _V7,
    ], 'Twelve bars, three chords, endless songs.'),
    Progression('minor-rock', 'Minor rock', true, [
      _i,
      _bVI,
      _bIII,
      _bVII,
    ], 'Big and moody. Stadium rock in a minor key.'),
    Progression('andalusian', 'Andalusian', true, [
      _i,
      _bVII,
      _bVI,
      _V,
    ], 'Four chords walking down, from flamenco.'),
    Progression('minor-blues', 'Minor three', true, [
      _i,
      _iv,
      _v,
      _i,
    ], 'The minor key version of three chords.'),
  ];
}
