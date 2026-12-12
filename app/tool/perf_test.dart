// Measures how much work each screen asks of the device per second, for the
// web-smoothness work. Run from app/:  flutter test tool/perf_test.dart
//
// For every screen it reports:
//  - fps wanted: how many frames per second the screen schedules while you
//    just look at it (0 when nothing moves, 60 when something animates),
//  - build ms: time to build, lay out and record one frame (Dart side),
//  - raster ms: time for Skia, the renderer the web build uses, to draw one
//    whole frame at 2x pixel density on the CPU,
//  - cost: fps wanted x (build + raster), in ms of work per second of
//    looking at the screen. 1000 would be a fully busy CPU core.
//  - drawing KB: the size of the drawing commands replayed every frame. The
//    web build redraws all of them each frame on the GPU, so this is the
//    closest stand-in here for how hard a phone's browser has to work.
//  - layers: offscreen layers (blur, fades) per frame; each is expensive.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parchord/app.dart';
import 'package:parchord/audio/speaker.dart';
import 'package:parchord/storage/store.dart';

import '../test/fake_mic.dart';

typedef Setup = Future<void> Function(WidgetTester t, FakeMic mic);

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f, warnIfMissed: false);
  for (var i = 0; i < 14; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

double _phase = 0;
Float32List tone(int n, double hz) {
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    out[i] = 0.4 * math.sin(_phase) + 0.15 * math.sin(2 * _phase);
    _phase += 2 * math.pi * hz / 44100;
  }
  return out;
}

final scenes = <String, (Setup, bool)>{
  'home': ((t, m) async {}, false),
  'tuner (quiet)': ((t, m) async => tap(t, find.bySemanticsLabel('Tune')), false),
  'tuner (string ringing)': ((t, m) async => tap(t, find.bySemanticsLabel('Tune')), true),
  'chords': ((t, m) async => tap(t, find.bySemanticsLabel('Chords')), false),
  'metronome (playing)': (
    (t, m) async {
      await tap(t, find.bySemanticsLabel('Tempo'));
      await tap(t, find.bySemanticsLabel('Start'));
    },
    false,
  ),
  'scales': ((t, m) async => tap(t, find.bySemanticsLabel(RegExp(r'^Scales\.'))), false),
  'progressions': (
    (t, m) async => tap(t, find.bySemanticsLabel(RegExp(r'^Progressions\.'))),
    false,
  ),
  'practice': ((t, m) async => tap(t, find.bySemanticsLabel(RegExp(r'^Practice\.'))), false),
  'practice (running)': (
    (t, m) async {
      await tap(t, find.bySemanticsLabel(RegExp(r'^Practice\.')));
      await tap(t, find.bySemanticsLabel('Start practising'));
    },
    false,
  ),
  'recorder': ((t, m) async => tap(t, find.bySemanticsLabel(RegExp(r'^Recorder\.'))), false),
  'recorder (recording)': (
    (t, m) async {
      await tap(t, find.bySemanticsLabel(RegExp(r'^Recorder\.')));
      await tap(t, find.bySemanticsLabel('Start recording'));
    },
    true,
  ),
  'looper': ((t, m) async => tap(t, find.bySemanticsLabel(RegExp(r'^Looper\.'))), false),
  'looper (recording)': (
    (t, m) async {
      await tap(t, find.bySemanticsLabel(RegExp(r'^Looper\.')));
      await tap(t, find.bySemanticsLabel('Start recording'));
    },
    true,
  ),
};

final results = <String, List<double>>{};

void main() {
  final only = Platform.environment['ONLY'];
  for (final entry in scenes.entries) {
    if (only != null && !entry.key.startsWith(only)) continue;
    testWidgets(entry.key, (tester) async {
      tester.view.physicalSize = const Size(390, 844) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      final mic = FakeMic();
      await tester.pumpWidget(
        ParchordApp(
          source: mic,
          speaker: SilentSpeaker(),
          store: MemoryStore({}),
          now: DateTime(2026, 12, 11, 21),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      final (setup, ringing) = entry.value;
      await setup(tester, mic);
      for (var i = 0; i < 30; i++) {
        if (ringing) mic.controller.add(tone(735, 110));
        await tester.pump(const Duration(milliseconds: 16));
      }

      const frames = 120;
      var scheduled = 0;
      final build = Stopwatch();
      final raster = <double>[];
      final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      for (var i = 0; i < frames; i++) {
        if (ringing) mic.controller.add(tone(735, 110));
        // Let a frame's worth of time pass (timers fire), then see whether
        // the screen asked to be redrawn.
        await tester.binding.delayed(const Duration(microseconds: 16667));
        final wants = tester.binding.hasScheduledFrame;
        if (wants) scheduled++;
        build.start();
        await tester.pump();
        build.stop();
        if (i % 12 == 6) {
          await tester.runAsync(() async {
            final sw = Stopwatch()..start();
            final img = await layer.toImage(const Rect.fromLTWH(0, 0, 780, 1688));
            sw.stop();
            img.dispose();
            raster.add(sw.elapsedMicroseconds / 1000);
          });
        }
      }
      // How much drawing the web renderer must replay each frame, and how many
      // offscreen layers (masks, opacity, filters) it must composite.
      var pictureBytes = 0;
      var offscreen = 0;
      void walk(Layer? l) {
        while (l != null) {
          if (l is PictureLayer) pictureBytes += l.picture?.approximateBytesUsed ?? 0;
          if (l is ShaderMaskLayer ||
              l is ImageFilterLayer ||
              l is BackdropFilterLayer ||
              l is ColorFilterLayer ||
              (l is OpacityLayer && (l.alpha ?? 255) < 255)) {
            offscreen++;
          }
          if (l is ContainerLayer) walk(l.firstChild);
          l = l.nextSibling;
        }
      }

      walk(layer);
      raster.sort();
      final fps = scheduled / frames * 60;
      final buildMs = build.elapsedMicroseconds / 1000 / math.max(1, scheduled);
      final rasterMs = raster[raster.length ~/ 2];
      final cost = fps * (buildMs + rasterMs);
      results[entry.key] = [fps, buildMs, rasterMs, cost];
      // ignore: avoid_print
      print(
        'PERF ${entry.key.padRight(24)} fps wanted ${fps.toStringAsFixed(0).padLeft(3)}'
        '  build ${buildMs.toStringAsFixed(2).padLeft(6)} ms'
        '  raster ${rasterMs.toStringAsFixed(2).padLeft(6)} ms'
        '  cost ${cost.toStringAsFixed(0).padLeft(5)} ms/s'
        '  drawing ${(pictureBytes / 1024).toStringAsFixed(0).padLeft(4)} KB'
        '  layers $offscreen',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
