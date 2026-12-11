import 'package:flutter/foundation.dart';

import 'chord_theory.dart';
import 'voicings.dart';

/// What the chord library is showing. Lives above the screen so the chord
/// you were on is still there when you come back.
class ChordLibrary extends ChangeNotifier {
  int _root = 0;
  Quality _quality = Qualities.major;
  int _shape = 0;
  bool _showNotes = false;
  bool _lefty = false;
  int _capo = 0;

  /// The highest capo fret offered.
  static const maxCapo = 7;

  Root get root => roots[_root];
  int get rootIndex => _root;
  Quality get quality => _quality;
  Chord get chord => Chord(root, _quality);
  List<Voicing> get shapes {
    if (_cacheKey != (chord.symbol, _capo)) {
      _cacheKey = (chord.symbol, _capo);
      _cache = capoVoicingsFor(chord, _capo);
    }
    return _cache;
  }

  (String, int)? _cacheKey;
  List<Voicing> _cache = const [];

  /// The capo fret, or 0 for none. With a capo the screen still names the
  /// chord you hear, and shows the shape your hand makes above the capo.
  int get capo => _capo;
  int get shapeIndex => _shape.clamp(0, shapes.length - 1);
  Voicing get voicing => shapes[shapeIndex];
  bool get showNotes => _showNotes;
  bool get lefty => _lefty;

  void setRoot(int i) {
    if (i == _root) return;
    _root = i;
    _keepPosition();
    notifyListeners();
  }

  void setQuality(Quality q) {
    if (q == _quality) return;
    _quality = q;
    _keepPosition();
    notifyListeners();
  }

  /// Switching chords keeps the hand near where it was: an E-shape barre at
  /// fret 5 moves to the closest shape of the new chord, not back to the nut.
  int _lastFret = 0;
  void _keepPosition() {
    final list = shapes;
    var best = 0;
    var bestD = 1 << 30;
    for (var i = 0; i < list.length; i++) {
      final d = (list[i].lowestFret - _lastFret).abs() * 2 + (i == 0 ? 0 : 1);
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    _shape = best;
  }

  void setShape(int i) {
    final n = shapes.length;
    final next = i.clamp(0, n - 1);
    if (next == shapeIndex) return;
    _shape = next;
    _lastFret = voicing.lowestFret;
    notifyListeners();
  }

  void nextShape() => setShape(shapeIndex + 1);
  void previousShape() => setShape(shapeIndex - 1);

  void setCapo(int fret) {
    final v = fret.clamp(0, maxCapo);
    if (v == _capo) return;
    _capo = v;
    _shape = 0;
    _lastFret = voicing.lowestFret;
    notifyListeners();
  }

  void setShowNotes(bool v) {
    if (v == _showNotes) return;
    _showNotes = v;
    notifyListeners();
  }

  void setLefty(bool v) {
    if (v == _lefty) return;
    _lefty = v;
    notifyListeners();
  }

  /// Reads a chord name typed by the player, such as "F#m7", "Bbmaj7" or
  /// "e minor". Returns false when it isn't a chord the library knows.
  bool find(String text) {
    final parsed = parseChord(text);
    if (parsed == null) return false;
    _root = roots.indexWhere((r) => r.pc == parsed.root.pc);
    _quality = parsed.quality;
    _keepPosition();
    notifyListeners();
    return true;
  }
}

const _qualityWords = <String, String>{
  '': 'maj',
  'maj': 'maj',
  'major': 'maj',
  'M': 'maj',
  'm': 'min',
  'min': 'min',
  'minor': 'min',
  '-': 'min',
  '7': '7',
  'dom7': '7',
  'seventh': '7',
  'maj7': 'maj7',
  'M7': 'maj7',
  'major7': 'maj7',
  'majorseventh': 'maj7',
  'Δ': 'maj7',
  'Δ7': 'maj7',
  'm7': 'm7',
  'min7': 'm7',
  '-7': 'm7',
  'minor7': 'm7',
  'minorseventh': 'm7',
  'sus2': 'sus2',
  'sus4': 'sus4',
  'sus': 'sus4',
  '7sus4': '7sus4',
  '7sus': '7sus4',
  'add9': 'add9',
  'add2': 'add9',
  '9': '9',
  'dom9': '9',
  '6': '6',
  'maj6': '6',
  'm6': 'm6',
  'min6': 'm6',
  'dim': 'dim',
  '°': 'dim',
  'o': 'dim',
  'diminished': 'dim',
  'dim7': 'dim7',
  '°7': 'dim7',
  'o7': 'dim7',
  'm7b5': 'm7b5',
  'm7♭5': 'm7b5',
  'ø': 'm7b5',
  'ø7': 'm7b5',
  'halfdiminished': 'm7b5',
  'aug': 'aug',
  '+': 'aug',
  'augmented': 'aug',
  '5': '5',
  'power': '5',
};

/// Parses a typed chord name. Accepts # and b for sharp and flat.
Chord? parseChord(String text) {
  var s = text.trim().replaceAll(' ', '').replaceAll('chord', '');
  if (s.isEmpty) return null;
  const letters = 'CDEFGAB';
  final letter = letters.indexOf(s[0].toUpperCase());
  if (letter < 0) return null;
  s = s.substring(1);
  var acc = 0;
  if (s.startsWith('#') || s.startsWith('♯') || s.toLowerCase().startsWith('sharp')) {
    acc = 1;
    s = s.toLowerCase().startsWith('sharp') ? s.substring(5) : s.substring(1);
  } else if (s.startsWith('♭') ||
      s.toLowerCase().startsWith('flat') ||
      (s.startsWith('b') && !s.startsWith('b5'))) {
    acc = -1;
    s = s.toLowerCase().startsWith('flat') ? s.substring(4) : s.substring(1);
  }
  // Keep "M7" (major) apart from "m7" (minor); lower-case the long words.
  final key = s.length > 2 ? s.toLowerCase() : s;
  final id = _qualityWords[key] ?? _qualityWords[s.toLowerCase()];
  if (id == null) return null;
  final q = Qualities.all.firstWhere((q) => q.id == id);
  final pc = (const [0, 2, 4, 5, 7, 9, 11][letter] + acc) % 12;
  final root = roots.firstWhere((r) => r.pc == pc);
  return Chord(root, q);
}
