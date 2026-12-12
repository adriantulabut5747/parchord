import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/audio/mic.dart';
import 'package:parchord/pitch/notes.dart';
import 'package:parchord/tuner/tuner_controller.dart';

import 'fake_mic.dart';
import 'signals.dart';

void main() {
  late DateTime now;
  TunerController make(FakeMic mic) =>
      TunerController(source: mic, haptics: false, clock: () => now);

  /// Feeds [seconds] of a tone in 1024-sample chunks, like the phone does.
  void play(TunerController c, double hz, {double seconds = 0.3, double noise = 0}) {
    final chunks = (seconds * 44100 / 1024).ceil();
    for (var i = 0; i < chunks; i++) {
      c.addSamples(pluck(hz, length: 1024, offset: i * 1024, noise: noise, noiseSeed: i + 1));
      now = now.add(const Duration(milliseconds: 23));
    }
  }

  setUp(() => now = DateTime(2026, 12, 11));

  test('picks the string automatically and reports flat', () async {
    final c = make(FakeMic());
    await c.start();
    expect(c.isListening, isTrue);

    play(c, detune(110, -20));
    expect(c.reading!.stringIndex, 1);
    expect(c.reading!.note.label, 'A2');
    expect(c.reading!.cents, closeTo(-20, 1.5));
    expect(c.mood, HumMood.flat);
  });

  test('sharp and in tune moods', () async {
    final c = make(FakeMic());
    await c.start();
    play(c, detune(196, 15));
    expect(c.mood, HumMood.sharp);
    play(c, 196, seconds: 0.6);
    expect(c.mood, HumMood.inTune);
    expect(c.reading!.note.label, 'G3');
  });

  test('a picked string is measured even when another is closer', () async {
    final c = make(FakeMic());
    await c.start();
    c.pickString(0); // low E
    play(c, 87.31); // F2, a semitone up
    expect(c.reading!.stringIndex, 0);
    expect(c.reading!.cents, closeTo(100, 2));
    c.pickString(0); // tap again for automatic
    expect(c.pinnedString, isNull);
  });

  test('shows nothing rather than a doubtful reading in heavy noise', () async {
    final c = make(FakeMic());
    await c.start();
    // Low E buried in noise: the detector still finds a pitch, but it is
    // only about 0.86 periodic and over a third of a semitone out.
    final buffer = pluck(Tunings.standard.strings.first.frequency(), noise: 0.035, seed: 2);
    for (var i = 0; i < 10; i++) {
      c.addSamples(buffer);
      now = now.add(const Duration(milliseconds: 23));
    }
    expect(c.reading, isNull);
    expect(c.mood, HumMood.listening);
  });

  test('smoothing keeps a noisy string steady', () async {
    final c = make(FakeMic());
    await c.start();
    for (final string in Tunings.standard.strings) {
      final target = detune(string.frequency(), 6);
      play(c, target, seconds: 1, noise: 0.01);
      expect(c.reading!.note, string);
      expect(c.reading!.cents, closeTo(6, 2));
    }
  });

  test('chromatic mode finds any note', () async {
    final c = make(FakeMic());
    await c.start();
    c.setChromatic(true);
    play(c, 261.63);
    expect(c.reading!.note.label, 'C4');
    expect(c.reading!.stringIndex, isNull);
  });

  test('reference pitch changes the target', () async {
    final c = make(FakeMic());
    await c.start();
    c.setA4(442);
    play(c, 110, seconds: 0.6);
    expect(c.reading!.cents, closeTo(centsBetween(110, 442 / 4), 1.5));
  });

  test('goes back to listening after the string stops', () async {
    final c = make(FakeMic());
    await c.start();
    play(c, 82.41);
    expect(c.isHearing, isTrue);
    for (var i = 0; i < 80; i++) {
      c.addSamples(pluck(0, length: 1024, harmonics: const [0]));
      now = now.add(const Duration(milliseconds: 23));
    }
    expect(c.isHearing, isFalse);
    expect(c.mood, HumMood.listening);
  });

  test('asks for the microphone and opens settings when blocked', () async {
    final mic = FakeMic(initial: MicPermission.notGranted);
    final c = make(mic);
    await c.start();
    expect(c.isListening, isFalse);
    await c.allowMicrophone();
    expect(c.permission, MicPermission.granted);
    expect(c.isListening, isTrue);

    final blocked = FakeMic(initial: MicPermission.blocked);
    final c2 = make(blocked);
    await c2.start();
    await c2.allowMicrophone();
    expect(blocked.settingsOpened, 1);
    expect(c2.isListening, isFalse);
  });

  test('stop releases the microphone', () async {
    final mic = FakeMic();
    final c = make(mic);
    await c.start();
    expect(mic.controller.hasListener, isTrue);
    await c.stop();
    expect(mic.controller.hasListener, isFalse);
  });
}
