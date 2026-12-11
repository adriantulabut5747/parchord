import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/audio/synth.dart';
import 'package:parchord/chords/chord_theory.dart';
import 'package:parchord/theory/scales.dart';

Root _root(String name) => roots.firstWhere((r) => r.name == name);

void main() {
  group('scales', () {
    test('spell with the right letters', () {
      expect(Scales.major.notesFrom(_root('A')), ['A', 'B', 'C♯', 'D', 'E', 'F♯', 'G♯']);
      expect(Scales.minor.notesFrom(_root('C')), ['C', 'D', 'E♭', 'F', 'G', 'A♭', 'B♭']);
      expect(Scales.minorPentatonic.notesFrom(_root('A')), ['A', 'C', 'D', 'E', 'G']);
      expect(Scales.blues.notesFrom(_root('E')), ['E', 'G', 'A', 'B♭', 'B', 'D']);
    });

    test('every scale in every key uses distinct letters where it has seven notes', () {
      for (final scale in Scales.all.where((s) => s.intervals.length == 7)) {
        for (final root in roots) {
          final letters = scale.notesFrom(root).map((n) => n[0]).toSet();
          expect(letters.length, 7, reason: '${root.name} ${scale.name}');
        }
      }
    });

    test('the box starts on the root and only has scale notes', () {
      for (final scale in Scales.all) {
        for (final root in roots) {
          final box = scaleBox(scale, root);
          expect(box.first.string, 0, reason: '${root.name} ${scale.name}');
          expect(box.first.midi % 12, root.pc);
          for (final spot in box) {
            expect(scale.intervalOf(root, spot.midi % 12), isNotNull);
            expect(spot.fret, inInclusiveRange(0, neckFrets));
          }
          // Two octaves or close to it, in order with no repeats.
          expect(box.length, greaterThanOrEqualTo(scale.intervals.length * 2));
          for (var i = 1; i < box.length; i++) {
            expect(box[i].midi, greaterThan(box[i - 1].midi));
          }
        }
      }
    });

    test('A minor pentatonic is the box everybody learns', () {
      final box = scaleBox(Scales.minorPentatonic, _root('A'));
      expect(box.take(4).map((s) => (s.string, s.fret)).toList(), [(0, 5), (0, 8), (1, 5), (1, 7)]);
    });
  });

  group('progressions', () {
    test('spell in the key', () {
      final pop = Progressions.all.firstWhere((p) => p.id == 'pop');
      expect(pop.inKey(_root('G')).map((c) => c.symbol).toList(), ['G', 'D', 'Em', 'C']);
      expect(pop.inKey(_root('F')).map((c) => c.symbol).toList(), ['F', 'C', 'Dm', 'B♭']);
      final jazz = Progressions.all.firstWhere((p) => p.id == 'jazz');
      expect(jazz.inKey(_root('C')).map((c) => c.symbol).toList(), ['Dm7', 'G7', 'Cmaj7', 'Cmaj7']);
      final andalusian = Progressions.all.firstWhere((p) => p.id == 'andalusian');
      expect(andalusian.inKey(_root('A')).map((c) => c.symbol).toList(), ['Am', 'G', 'F', 'E']);
      final rock = Progressions.all.firstWhere((p) => p.id == 'minor-rock');
      expect(rock.inKey(_root('E')).map((c) => c.symbol).toList(), ['Em', 'C', 'G', 'D']);
    });

    test('every chord in every key is a root the library offers', () {
      for (final p in Progressions.all) {
        for (final key in roots) {
          for (final chord in p.inKey(key)) {
            expect(roots.any((r) => r.pc == chord.root.pc), isTrue);
          }
        }
      }
    });
  });

  group('synth', () {
    test('a looped progression is exactly its length and fades nowhere', () {
      final synth = Synth(sampleRate: 8000);
      final chords = [
        [40, 47, 52, 56, 59, 64],
        [null, 45, 52, 57, 60, 64],
      ];
      final once = synth.progression(chords, bpm: 120);
      final loop = synth.progression(chords, bpm: 120, loop: true);
      expect(loop.length, (2 * 2 * 8000).round());
      expect(once.length, greaterThan(loop.length));
      expect(loop.last.abs(), greaterThan(0));
    });

    test('a melody is one note per gap plus the tail', () {
      final synth = Synth(sampleRate: 8000);
      final out = synth.melody([60, 62, 64], gap: 0.25, tail: 1);
      expect(out.length, (2 * 0.25 * 8000 + 8000).round());
    });
  });
}
