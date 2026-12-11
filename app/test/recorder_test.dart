import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/audio/mic.dart';
import 'package:parchord/audio/speaker.dart';
import 'package:parchord/recorder/looper.dart';
import 'package:parchord/recorder/recorder.dart';
import 'package:parchord/recorder/wav.dart';
import 'package:parchord/storage/store.dart';

import 'fake_mic.dart';

Float32List tone(int n, {double v = 0.5}) => Float32List.fromList(List.filled(n, v));

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('wav', () {
    test('round trips', () {
      final s = Float32List.fromList([0, 0.5, -0.5, 1, -1]);
      final back = decodeWav(encodeWav(s, 22050))!;
      expect(back.sampleRate, 22050);
      expect(back.samples.length, 5);
      for (var i = 0; i < 5; i++) {
        expect(back.samples[i], closeTo(s[i], 0.001));
      }
    });

    test('rejects what isn\'t a wav', () {
      expect(decodeWav(Uint8List.fromList(List.filled(60, 1))), isNull);
    });

    test('resamples to the right length', () {
      expect(resample(tone(48000), 48000, 44100).length, 44100);
      expect(peaksOf(tone(1000, v: -0.25), 10), everyElement(closeTo(0.25, 1e-6)));
    });
  });

  group('recorder', () {
    test('records a take, keeps it on the phone, and plays it', () async {
      final mic = FakeMic();
      final store = MemoryStore();
      final speaker = SilentSpeaker();
      final r = RecorderController(
        source: mic,
        speaker: speaker,
        store: store,
        clock: () => DateTime(2026, 12, 11, 21),
      );
      await r.load();
      await r.record();
      expect(r.recording, isTrue);
      for (var i = 0; i < 10; i++) {
        mic.controller.add(tone(4410));
        await settle();
      }
      expect(r.recordedSeconds, closeTo(1, 1e-9));
      expect(r.livePeaks.value.length, 20);
      final take = await r.stop();
      expect(take, isNotNull);
      expect(take!.name, 'Take 1');
      expect(store.blobs[take.file], isNotNull);
      expect(store.files[RecorderController.indexFile], contains('Take 1'));

      final again = RecorderController(source: mic, speaker: speaker, store: store);
      await again.load();
      expect(again.takes.single.seconds, closeTo(1, 1e-9));

      await r.play(take, loop: true);
      expect(speaker.looping!.length, 44100);
      expect(r.playingId, take.id);
      await r.stopPlaying();
      expect(speaker.looping, isNull);

      final i = await r.remove(take);
      expect(r.takes, isEmpty);
      await r.restore(take, i);
      expect(r.takes.single.id, take.id);
      await r.remove(take);
      await r.forget(take);
      expect(store.blobs, isEmpty);
    });

    test('asks for the microphone and stays put when refused', () async {
      final mic = FakeMic(initial: MicPermission.notGranted, afterRequest: MicPermission.blocked);
      final r = RecorderController(source: mic, speaker: SilentSpeaker(), store: MemoryStore());
      await r.record();
      expect(r.recording, isFalse);
      expect(r.permission, MicPermission.blocked);
      expect(mic.listens, 0);
    });

    test('a blip is dropped', () async {
      final mic = FakeMic();
      final r = RecorderController(source: mic, speaker: SilentSpeaker(), store: MemoryStore());
      await r.record();
      mic.controller.add(tone(1000));
      await settle();
      expect(await r.stop(), isNull);
      expect(r.takes, isEmpty);
    });
  });

  group('looper', () {
    test('record, loop, overdub, undo, stop and clear', () async {
      final mic = FakeMic();
      final speaker = SilentSpeaker();
      final l = Looper(source: mic, speaker: speaker)..setLatency(0);

      await l.press();
      expect(l.state, LooperState.recording);
      for (var i = 0; i < 10; i++) {
        mic.controller.add(tone(4410, v: 0.2));
        await settle();
      }
      await l.press();
      expect(l.state, LooperState.playing);
      expect(l.length, 44100);
      expect(speaker.looping, isNotNull);
      expect(mic.listens, 1);

      // Overdub from halfway round; a full pass ends it by itself.
      speaker.position = 22050;
      await l.press();
      expect(l.state, LooperState.overdubbing);
      for (var i = 0; i < 10; i++) {
        mic.controller.add(tone(4410, v: 0.2));
        await settle();
      }
      expect(l.state, LooperState.playing);
      expect(l.layerCount, 2);
      final mixed = l.mix;
      expect(mixed[30000], closeTo(0.4 / 1.2, 1e-3));

      await l.undo();
      expect(l.layerCount, 1);
      await l.stop();
      expect(l.state, LooperState.stopped);
      expect(speaker.looping, isNull);
      await l.press();
      expect(l.state, LooperState.playing);
      await l.clear();
      expect(l.state, LooperState.empty);
      expect(speaker.looping, isNull);
      l.dispose();
    });

    test('a new layer lands where it was played, less the latency', () async {
      final mic = FakeMic();
      final speaker = SilentSpeaker();
      final l = Looper(source: mic, speaker: speaker)..setLatency(100);
      await l.press();
      for (var i = 0; i < 10; i++) {
        mic.controller.add(tone(4410, v: 0));
        await settle();
      }
      await l.press();
      speaker.position = 10000;
      await l.press();
      // A click right away is laid 100 ms (4410 samples) before 10000.
      final click = Float32List(4410)..[0] = 0.8;
      mic.controller.add(click);
      await settle();
      await l.press();
      expect(l.layerCount, 2);
      final m = l.mix;
      expect(m[10000 - 4410], greaterThan(0.3));
      expect(m[10000], 0);
      l.dispose();
    });
  });
}
