import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/chords/chord_theory.dart';
import 'package:parchord/chords/voicings.dart';

void main() {
  group('spelling', () {
    test('roots and enharmonics', () {
      expect(roots.map((r) => r.name).join(' '), 'C C♯ D E♭ E F F♯ G A♭ A B♭ B');
      expect(roots[1].enharmonic, 'D♭');
      expect(roots[3].enharmonic, 'D♯');
      expect(roots[0].enharmonic, isNull);
    });

    test('notes are spelled from the root', () {
      expect(const Chord(Root(0, 0), Qualities.dom7).noteNames, ['C', 'E', 'G', 'B♭']);
      expect(const Chord(Root(2, -1), Qualities.minor).noteNames, ['E♭', 'G♭', 'B♭']);
      expect(const Chord(Root(3, 1), Qualities.major).noteNames, ['F♯', 'A♯', 'C♯']);
      expect(const Chord(Root(6, 0), Qualities.halfDim).noteNames, ['B', 'D', 'F', 'A']);
      expect(const Chord(Root(0, 0), Qualities.dim7).noteNames, ['C', 'E♭', 'G♭', 'B♭♭']);
      expect(const Chord(Root(0, 0), Qualities.add9).noteNames, ['C', 'E', 'G', 'D']);
    });

    test('symbols and spoken names', () {
      expect(const Chord(Root(0, 1), Qualities.min7).symbol, 'C♯m7');
      expect(const Chord(Root(0, 1), Qualities.min7).spokenName, 'C sharp minor seventh');
      expect(const Chord(Root(6, -1), Qualities.major).spokenName, 'B flat major');
    });
  });

  group('every shape is playable and correct', () {
    for (final root in roots) {
      for (final q in Qualities.all) {
        final chord = Chord(root, q);
        test(chord.symbol, () {
          final vs = voicingsFor(chord);
          expect(vs, isNotEmpty, reason: 'no shape for ${chord.symbol}');
          for (final v in vs) {
            final why = '${chord.symbol} ${v.tab} (${v.shape})';
            final pcs = v.pitchClasses.whereType<int>().toSet();
            // Every note belongs to the chord.
            expect(
              pcs.difference({for (final i in q.pitchClasses) (i + root.pc) % 12}),
              isEmpty,
              reason: '$why: stray note',
            );
            // Every note the chord needs is there (the fifth may be left out).
            for (final i in q.intervals.where((i) => !i.optional)) {
              expect(
                pcs,
                contains((root.pc + i.semitones) % 12),
                reason: '$why: missing ${i.label}',
              );
            }
            // The root is in the bass.
            final bass = v.midi.whereType<int>().reduce((a, b) => a < b ? a : b);
            expect(bass % 12, root.pc, reason: '$why: root not in bass');
            // At least three strings ring (two for a power chord), with at
            // most one string muted between them, damped by a finger.
            final s = v.sounding;
            expect(s.length, greaterThanOrEqualTo(q == Qualities.power ? 2 : 3), reason: why);
            expect(s.last - s.first + 1 - s.length, lessThanOrEqualTo(1), reason: '$why: gaps');
            // Fingers: one per fretted string, none on open or muted strings,
            // and a finger on two strings only as a barre at one fret.
            for (var i = 0; i < 6; i++) {
              if (v.frets[i] > 0) {
                expect(v.fingers[i], inInclusiveRange(1, 4), reason: '$why: string $i');
              } else {
                expect(v.fingers[i], 0, reason: '$why: string $i');
              }
            }
            for (var f = 1; f <= 4; f++) {
              final frets = {
                for (var i = 0; i < 6; i++)
                  if (v.fingers[i] == f) v.frets[i],
              };
              expect(frets.length, lessThanOrEqualTo(1), reason: '$why: finger $f on two frets');
            }
            // Lower fingers sit on lower or equal frets.
            final byFinger = <int, int>{};
            for (var i = 0; i < 6; i++) {
              if (v.fingers[i] > 0) byFinger[v.fingers[i]] = v.frets[i];
            }
            final order = byFinger.keys.toList()..sort();
            for (var k = 1; k < order.length; k++) {
              expect(
                byFinger[order[k]]!,
                greaterThanOrEqualTo(byFinger[order[k - 1]]!),
                reason: '$why: fingers cross',
              );
            }
            // A hand spans at most four frets.
            if (v.lowestFret > 0) {
              expect(v.highestFret - v.lowestFret, lessThanOrEqualTo(3), reason: '$why: stretch');
            }
            expect(v.highestFret, lessThanOrEqualTo(15), reason: why);
          }
        });
      }
    }
  });

  test('common chords start with the shape everyone learns', () {
    String first(int letter, int acc, Quality q) =>
        voicingsFor(Chord(Root(letter, acc), q)).first.tab;
    expect(first(0, 0, Qualities.major), 'x32010');
    expect(first(4, 0, Qualities.major), '320003');
    expect(first(5, 0, Qualities.minor), 'x02210');
    expect(first(3, 0, Qualities.major), '133211');
    expect(first(6, 0, Qualities.dom7), 'x21202');
  });

  test('barres are found', () {
    final f = voicingsFor(const Chord(Root(3, 0), Qualities.major)).first;
    expect(f.barres.single.fret, 1);
    expect(f.barres.single.fromString, 0);
    expect(f.barres.single.toString_, 5);
    expect(f.baseFret, 1);
    final bb = voicingsFor(const Chord(Root(6, -1), Qualities.minor));
    expect(bb.map((v) => v.tab), contains('x13321'));
  });

  group('capo', () {
    test('an A at capo 2 is played as a G shape', () {
      final a = Chord(roots.firstWhere((r) => r.name == 'A'), Qualities.major);
      final v = capoVoicingsFor(a, 2).first;
      expect(v.capoShape, 'G');
      expect(v.frets, [5, 4, 2, 2, 2, 5]);
      expect(v.positionLabel, 'G shape, capo 2');
      expect(v.ringsOpen(2), isTrue);
      expect(v.midi.first, 45, reason: 'the low string sounds A');
    });

    for (final root in roots) {
      for (final q in Qualities.all) {
        test('${Chord(root, q).symbol} works with every capo', () {
          final chord = Chord(root, q);
          final pcs = {for (final n in chord.noteNames) n};
          for (var capo = 1; capo <= 7; capo++) {
            final shapes = capoVoicingsFor(chord, capo);
            expect(shapes, isNotEmpty, reason: 'capo $capo');
            for (final v in shapes) {
              for (var s = 0; s < 6; s++) {
                final pc = v.pitchClasses[s];
                if (pc == null) continue;
                expect(pcs, contains(chord.nameOf(pc)), reason: '${v.tab} capo $capo');
                expect(v.frets[s], greaterThanOrEqualTo(capo), reason: '${v.tab} capo $capo');
              }
              final bass = v.pitchClasses.firstWhere((p) => p != null)!;
              expect(bass, root.pc, reason: 'root in the bass, ${v.tab} capo $capo');
            }
          }
        });
      }
    }
  });
}
