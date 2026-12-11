import 'dart:math' as math;

import 'chord_theory.dart';

/// Open-string pitch classes of standard tuning, low E first.
const standardOpen = [4, 9, 2, 7, 11, 4];

/// MIDI notes of the open strings in standard tuning, low E first.
const standardOpenMidi = [40, 45, 50, 55, 59, 64];

/// One way to play a chord on six strings.
class Voicing {
  const Voicing(this.frets, this.fingers, this.shape, {this.capo = 0, this.capoShape});

  /// Fret per string, low E first. −1 means the string isn't played,
  /// 0 means it rings open.
  final List<int> frets;

  /// Finger per string: 1 index to 4 little finger, 0 for none.
  final List<int> fingers;

  /// Where the shape comes from: "Open", "E shape", "A shape" or "D shape".
  final String shape;

  /// The fret the capo is clamped at, or 0 for none. With a capo, [frets]
  /// are still counted from the nut, and a string at the capo's fret with no
  /// finger rings "open" against the capo.
  final int capo;

  /// With a capo, the chord the hand makes, such as "G" for an A played as a
  /// G shape at capo 2.
  final String? capoShape;

  /// This shape played with a capo at [fret]: every played string moves up.
  Voicing withCapo(int fret, String shapeName) => Voicing(
    [for (final f in frets) f < 0 ? f : f + fret],
    fingers,
    shape,
    capo: fret,
    capoShape: shapeName,
  );

  /// Whether string [s] rings open, or against the capo.
  bool ringsOpen(int s) => frets[s] >= 0 && frets[s] == capo && fingers[s] == 0;

  Iterable<int> get _fretted => [
    for (var s = 0; s < 6; s++)
      if (frets[s] > 0 && !ringsOpen(s)) frets[s],
  ];

  int get lowestFret => _fretted.isEmpty ? 0 : _fretted.reduce((a, b) => a < b ? a : b);
  int get highestFret => _fretted.isEmpty ? 0 : _fretted.reduce((a, b) => a > b ? a : b);

  /// The fret drawn at the top of the diagram: 1 when the shape fits next to
  /// the nut, otherwise its lowest fretted note.
  int get baseFret {
    if (highestFret <= 4) return 1;
    return capo > 0 ? math.min(capo, lowestFret) : lowestFret;
  }

  bool get isOpen => baseFret == 1;

  /// Strings that sound, low E first.
  List<int> get sounding => [
    for (var s = 0; s < 6; s++)
      if (frets[s] >= 0) s,
  ];

  /// MIDI note per string, or null when muted.
  List<int?> get midi => [
    for (var s = 0; s < 6; s++) frets[s] < 0 ? null : standardOpenMidi[s] + frets[s],
  ];

  /// Pitch class per string, or null when muted.
  List<int?> get pitchClasses => [
    for (var s = 0; s < 6; s++) frets[s] < 0 ? null : (standardOpen[s] + frets[s]) % 12,
  ];

  /// Bars: one finger held across several strings at the same fret.
  List<Barre> get barres {
    final out = <Barre>[];
    for (var f = 1; f <= 4; f++) {
      final strings = [
        for (var s = 0; s < 6; s++)
          if (fingers[s] == f) s,
      ];
      if (strings.length < 2) continue;
      final fret = frets[strings.first];
      if (strings.any((s) => frets[s] != fret)) continue;
      out.add(Barre(f, fret, strings.first, strings.last));
    }
    return out;
  }

  /// Chord-chart shorthand, such as x32010.
  String get tab => frets
      .map(
        (f) => f < 0
            ? 'x'
            : f > 9
            ? '($f)'
            : '$f',
      )
      .join();

  String get positionLabel {
    if (capo > 0 && capoShape != null) return '$capoShape shape, capo $capo';
    if (capo > 0) return '$shape, fret $lowestFret, capo $capo';
    return isOpen || shape == 'Open' ? shape : '$shape, fret $lowestFret';
  }
}

class Barre {
  const Barre(this.finger, this.fret, this.fromString, this.toString_);

  final int finger;
  final int fret;
  final int fromString;
  final int toString_;
}

/// A shape that moves up the neck. [offsets] are frets above the root fret
/// on [rootString] (null for a muted string).
class _Template {
  const _Template(this.rootString, this.offsets, this.fingers);

  final int rootString;
  final List<int?> offsets;
  final List<int> fingers;

  String get shape => const ['E shape', 'A shape', 'D shape'][rootString];

  Voicing? at(int rootPc) {
    final r0 = (rootPc - standardOpen[rootString]) % 12;
    final minOffset = offsets.whereType<int>().reduce((a, b) => a < b ? a : b);
    final maxOffset = offsets.whereType<int>().reduce((a, b) => a > b ? a : b);
    for (final r in [r0, r0 + 12]) {
      // Fretted fingers need a real fret: at fret 0 the shape would turn into
      // an open chord with different fingering.
      if (r + minOffset < 1) continue;
      if (r + maxOffset > 15) return null;
      return Voicing([for (final o in offsets) o == null ? -1 : r + o], fingers, shape);
    }
    return null;
  }
}

const _ = null;

/// Movable shapes per chord type: E shape (root on the low E string), A shape
/// (root on the A string) and D shape (root on the D string).
const Map<String, List<_Template>> _templates = {
  'maj': [
    _Template(0, [0, 2, 2, 1, 0, 0], [1, 3, 4, 2, 1, 1]),
    _Template(1, [_, 0, 2, 2, 2, 0], [0, 1, 3, 3, 3, 1]),
    _Template(2, [_, _, 0, 2, 3, 2], [0, 0, 1, 2, 4, 3]),
  ],
  'min': [
    _Template(0, [0, 2, 2, 0, 0, 0], [1, 3, 4, 1, 1, 1]),
    _Template(1, [_, 0, 2, 2, 1, 0], [0, 1, 3, 4, 2, 1]),
    _Template(2, [_, _, 0, 2, 3, 1], [0, 0, 1, 3, 4, 2]),
  ],
  '7': [
    _Template(0, [0, 2, 0, 1, 0, 0], [1, 3, 1, 2, 1, 1]),
    _Template(1, [_, 0, 2, 0, 2, 0], [0, 1, 3, 1, 4, 1]),
    _Template(2, [_, _, 0, 2, 1, 2], [0, 0, 1, 3, 2, 4]),
  ],
  'maj7': [
    _Template(0, [0, _, 1, 1, 0, _], [1, 0, 3, 4, 2, 0]),
    _Template(1, [_, 0, 2, 1, 2, 0], [0, 1, 3, 2, 4, 1]),
    _Template(2, [_, _, 0, 2, 2, 2], [0, 0, 1, 3, 3, 3]),
  ],
  'm7': [
    _Template(0, [0, 2, 0, 0, 0, 0], [1, 3, 1, 1, 1, 1]),
    _Template(1, [_, 0, 2, 0, 1, 0], [0, 1, 3, 1, 2, 1]),
    _Template(2, [_, _, 0, 2, 1, 1], [0, 0, 1, 3, 2, 2]),
  ],
  'sus2': [
    _Template(1, [_, 0, 2, 2, 0, 0], [0, 1, 3, 4, 1, 1]),
    _Template(2, [_, _, 0, 2, 3, 0], [0, 0, 1, 3, 4, 1]),
  ],
  'sus4': [
    _Template(0, [0, 2, 2, 2, 0, 0], [1, 2, 3, 4, 1, 1]),
    _Template(1, [_, 0, 2, 2, 3, 0], [0, 1, 2, 3, 4, 1]),
    _Template(2, [_, _, 0, 2, 3, 3], [0, 0, 1, 2, 3, 4]),
  ],
  '7sus4': [
    _Template(0, [0, 2, 0, 2, 0, 0], [1, 3, 1, 4, 1, 1]),
    _Template(1, [_, 0, 2, 0, 3, 0], [0, 1, 3, 1, 4, 1]),
  ],
  'add9': [
    _Template(0, [0, _, 2, 1, 0, 2], [1, 0, 3, 2, 1, 4]),
    _Template(1, [_, 0, -1, -3, 0, _], [0, 3, 2, 1, 4, 0]),
  ],
  '9': [
    _Template(1, [_, 0, -1, 0, 0, 0], [0, 2, 1, 3, 3, 3]),
  ],
  '6': [
    _Template(1, [_, 0, 2, 2, 2, 2], [0, 1, 3, 3, 3, 3]),
    _Template(2, [_, _, 0, 2, 0, 2], [0, 0, 1, 3, 1, 4]),
  ],
  'm6': [
    _Template(1, [_, 0, 2, 2, 1, 2], [0, 1, 3, 3, 2, 4]),
    _Template(2, [_, _, 0, 2, 0, 1], [0, 0, 1, 3, 1, 2]),
  ],
  'dim': [
    _Template(1, [_, 0, 1, 2, 1, _], [0, 1, 2, 4, 3, 0]),
    _Template(2, [_, _, 0, 1, 3, 1], [0, 0, 1, 2, 4, 3]),
  ],
  'dim7': [
    _Template(0, [0, _, -1, 0, -1, _], [2, 0, 1, 3, 1, 0]),
    _Template(1, [_, 0, 1, -1, 1, _], [0, 2, 3, 1, 4, 0]),
    _Template(2, [_, _, 0, 1, 0, 1], [0, 0, 1, 3, 2, 4]),
  ],
  'm7b5': [
    _Template(0, [0, _, 0, 0, -1, _], [2, 0, 3, 4, 1, 0]),
    _Template(1, [_, 0, 1, 0, 1, _], [0, 1, 3, 2, 4, 0]),
    _Template(2, [_, _, 0, 1, 1, 1], [0, 0, 1, 2, 2, 2]),
  ],
  'aug': [
    _Template(0, [0, _, 2, 1, 1, _], [1, 0, 4, 2, 3, 0]),
    _Template(1, [_, 0, -1, -2, -2, _], [0, 4, 3, 1, 1, 0]),
    _Template(2, [_, _, 0, 3, 3, 2], [0, 0, 1, 3, 4, 2]),
  ],
  '5': [
    _Template(0, [0, 2, 2, _, _, _], [1, 3, 4, 0, 0, 0]),
    _Template(1, [_, 0, 2, 2, _, _], [0, 1, 3, 4, 0, 0]),
  ],
};

/// Open-position shapes, keyed by root pitch class and chord type.
const Map<(int, String), List<Voicing>> _open = {
  (0, 'maj'): [
    Voicing([-1, 3, 2, 0, 1, 0], [0, 3, 2, 0, 1, 0], 'Open'),
  ],
  (2, 'maj'): [
    Voicing([-1, -1, 0, 2, 3, 2], [0, 0, 0, 1, 3, 2], 'Open'),
  ],
  (4, 'maj'): [
    Voicing([0, 2, 2, 1, 0, 0], [0, 2, 3, 1, 0, 0], 'Open'),
  ],
  (7, 'maj'): [
    Voicing([3, 2, 0, 0, 0, 3], [2, 1, 0, 0, 0, 3], 'Open'),
  ],
  (9, 'maj'): [
    Voicing([-1, 0, 2, 2, 2, 0], [0, 0, 1, 2, 3, 0], 'Open'),
  ],
  (9, 'min'): [
    Voicing([-1, 0, 2, 2, 1, 0], [0, 0, 2, 3, 1, 0], 'Open'),
  ],
  (2, 'min'): [
    Voicing([-1, -1, 0, 2, 3, 1], [0, 0, 0, 2, 3, 1], 'Open'),
  ],
  (4, 'min'): [
    Voicing([0, 2, 2, 0, 0, 0], [0, 2, 3, 0, 0, 0], 'Open'),
  ],
  (0, '7'): [
    Voicing([-1, 3, 2, 3, 1, 0], [0, 3, 2, 4, 1, 0], 'Open'),
  ],
  (2, '7'): [
    Voicing([-1, -1, 0, 2, 1, 2], [0, 0, 0, 2, 1, 3], 'Open'),
  ],
  (4, '7'): [
    Voicing([0, 2, 0, 1, 0, 0], [0, 2, 0, 1, 0, 0], 'Open'),
  ],
  (7, '7'): [
    Voicing([3, 2, 0, 0, 0, 1], [3, 2, 0, 0, 0, 1], 'Open'),
  ],
  (9, '7'): [
    Voicing([-1, 0, 2, 0, 2, 0], [0, 0, 2, 0, 3, 0], 'Open'),
  ],
  (11, '7'): [
    Voicing([-1, 2, 1, 2, 0, 2], [0, 2, 1, 3, 0, 4], 'Open'),
  ],
  (0, 'maj7'): [
    Voicing([-1, 3, 2, 0, 0, 0], [0, 3, 2, 0, 0, 0], 'Open'),
  ],
  (2, 'maj7'): [
    Voicing([-1, -1, 0, 2, 2, 2], [0, 0, 0, 1, 1, 1], 'Open'),
  ],
  (4, 'maj7'): [
    Voicing([0, 2, 1, 1, 0, 0], [0, 3, 1, 2, 0, 0], 'Open'),
  ],
  (5, 'maj7'): [
    Voicing([-1, -1, 3, 2, 1, 0], [0, 0, 3, 2, 1, 0], 'Open'),
  ],
  (7, 'maj7'): [
    Voicing([3, 2, 0, 0, 0, 2], [3, 2, 0, 0, 0, 1], 'Open'),
  ],
  (9, 'maj7'): [
    Voicing([-1, 0, 2, 1, 2, 0], [0, 0, 2, 1, 3, 0], 'Open'),
  ],
  (9, 'm7'): [
    Voicing([-1, 0, 2, 0, 1, 0], [0, 0, 2, 0, 1, 0], 'Open'),
  ],
  (2, 'm7'): [
    Voicing([-1, -1, 0, 2, 1, 1], [0, 0, 0, 2, 1, 1], 'Open'),
  ],
  (4, 'm7'): [
    Voicing([0, 2, 0, 0, 0, 0], [0, 2, 0, 0, 0, 0], 'Open'),
  ],
  (2, 'sus2'): [
    Voicing([-1, -1, 0, 2, 3, 0], [0, 0, 0, 1, 3, 0], 'Open'),
  ],
  (9, 'sus2'): [
    Voicing([-1, 0, 2, 2, 0, 0], [0, 0, 1, 2, 0, 0], 'Open'),
  ],
  (4, 'sus4'): [
    Voicing([0, 2, 2, 2, 0, 0], [0, 2, 3, 4, 0, 0], 'Open'),
  ],
  (9, 'sus4'): [
    Voicing([-1, 0, 2, 2, 3, 0], [0, 0, 1, 2, 3, 0], 'Open'),
  ],
  (2, 'sus4'): [
    Voicing([-1, -1, 0, 2, 3, 3], [0, 0, 0, 1, 3, 4], 'Open'),
  ],
  (4, '7sus4'): [
    Voicing([0, 2, 0, 2, 0, 0], [0, 2, 0, 3, 0, 0], 'Open'),
  ],
  (9, '7sus4'): [
    Voicing([-1, 0, 2, 0, 3, 0], [0, 0, 2, 0, 3, 0], 'Open'),
  ],
  (2, '7sus4'): [
    Voicing([-1, -1, 0, 2, 1, 3], [0, 0, 0, 2, 1, 4], 'Open'),
  ],
  (0, 'add9'): [
    Voicing([-1, 3, 2, 0, 3, 0], [0, 2, 1, 0, 3, 0], 'Open'),
  ],
  (4, 'add9'): [
    Voicing([0, 2, 4, 1, 0, 0], [0, 2, 4, 1, 0, 0], 'Open'),
  ],
  (7, 'add9'): [
    Voicing([3, 0, 0, 2, 0, 3], [2, 0, 0, 1, 0, 3], 'Open'),
  ],
  (2, 'add9'): [
    Voicing([-1, 5, 4, 2, 3, 0], [0, 4, 3, 1, 2, 0], 'Open'),
  ],
  (4, '9'): [
    Voicing([0, 2, 0, 1, 0, 2], [0, 2, 0, 1, 0, 3], 'Open'),
  ],
  (0, '6'): [
    Voicing([-1, 3, 2, 2, 1, 0], [0, 4, 2, 3, 1, 0], 'Open'),
  ],
  (2, '6'): [
    Voicing([-1, -1, 0, 2, 0, 2], [0, 0, 0, 2, 0, 3], 'Open'),
  ],
  (4, '6'): [
    Voicing([0, 2, 2, 1, 2, 0], [0, 2, 3, 1, 4, 0], 'Open'),
  ],
  (7, '6'): [
    Voicing([3, 2, 0, 0, 0, 0], [2, 1, 0, 0, 0, 0], 'Open'),
  ],
  (9, '6'): [
    Voicing([-1, 0, 2, 2, 2, 2], [0, 0, 1, 1, 1, 1], 'Open'),
  ],
  (9, 'm6'): [
    Voicing([-1, 0, 2, 2, 1, 2], [0, 0, 2, 3, 1, 4], 'Open'),
  ],
  (4, 'm6'): [
    Voicing([0, 2, 2, 0, 2, 0], [0, 2, 3, 0, 4, 0], 'Open'),
  ],
  (2, 'm6'): [
    Voicing([-1, -1, 0, 2, 0, 1], [0, 0, 0, 2, 0, 1], 'Open'),
  ],
  (2, 'dim'): [
    Voicing([-1, -1, 0, 1, 3, 1], [0, 0, 0, 1, 3, 2], 'Open'),
  ],
  (2, 'm7b5'): [
    Voicing([-1, -1, 0, 1, 1, 1], [0, 0, 0, 1, 1, 1], 'Open'),
  ],
  (4, 'aug'): [
    Voicing([0, 3, 2, 1, 1, 0], [0, 4, 3, 1, 2, 0], 'Open'),
  ],
  (4, '5'): [
    Voicing([0, 2, 2, -1, -1, -1], [0, 1, 2, 0, 0, 0], 'Open'),
  ],
  (9, '5'): [
    Voicing([-1, 0, 2, 2, -1, -1], [0, 0, 1, 2, 0, 0], 'Open'),
  ],
  (2, '5'): [
    Voicing([-1, -1, 0, 2, 3, -1], [0, 0, 0, 1, 3, 0], 'Open'),
  ],
};

/// Every shape the library knows for [chord], open shapes first, then up the
/// neck.
List<Voicing> voicingsFor(Chord chord) {
  final out = <Voicing>[...?_open[(chord.root.pc, chord.quality.id)]];
  for (final t in _templates[chord.quality.id] ?? const <_Template>[]) {
    final v = t.at(chord.root.pc);
    if (v != null && !out.any((o) => o.tab == v.tab)) out.add(v);
  }
  out.sort((a, b) {
    final ao = a.shape == 'Open', bo = b.shape == 'Open';
    if (ao != bo) return ao ? -1 : 1;
    return a.lowestFret.compareTo(b.lowestFret);
  });
  return out;
}

/// The shapes for [chord] with a capo at [capo].
///
/// First the open shapes that sound as [chord] above the capo (an A at
/// capo 2 is played as a G shape), then the movable shapes that fit above
/// the capo with no open strings.
List<Voicing> capoVoicingsFor(Chord chord, int capo) {
  if (capo <= 0) return voicingsFor(chord);
  final shapeRoot = roots.firstWhere((r) => r.pc == (chord.root.pc - capo) % 12);
  final shapeChord = Chord(shapeRoot, chord.quality);
  final out = <Voicing>[
    for (final v in voicingsFor(shapeChord))
      if (v.shape == 'Open' && v.highestFret + capo <= 15) v.withCapo(capo, shapeChord.symbol),
  ];
  for (final v in voicingsFor(chord)) {
    if (v.shape == 'Open' || v.frets.contains(0) || v.lowestFret <= capo) continue;
    final moved = Voicing(v.frets, v.fingers, v.shape, capo: capo);
    if (!out.any((o) => o.tab == moved.tab)) out.add(moved);
  }
  if (out.isEmpty) {
    // Nothing fits as it is: move the shape chord's barre shapes up by the
    // capo, so the hand still has something to play.
    for (final v in voicingsFor(shapeChord)) {
      if (v.shape == 'Open' || v.highestFret + capo > 20) continue;
      final moved = v.withCapo(capo, shapeChord.symbol);
      out.add(Voicing(moved.frets, moved.fingers, moved.shape, capo: capo));
    }
  }
  return out;
}
