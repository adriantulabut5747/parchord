// Renders every screen to PNG with the real font, for design reviews.
//
// Run from app/:  flutter test tool/screens_test.dart --update-goldens
// Pictures land in ../../shots (outside the repo).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parchord/app.dart';
import 'package:parchord/practice/practice_log.dart';
import 'package:parchord/storage/store.dart';
import 'package:parchord/audio/speaker.dart';

import '../test/fake_mic.dart';
import '../test/signals.dart';

Future<void> _font(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final bytes = File(p).readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

const _out = '../../../shots';

typedef Scene = Future<void> Function(WidgetTester t, FakeMic mic);

final sizes = <String, Size>{
  'phone': const Size(390, 844),
  'small': const Size(360, 640),
  'tablet': const Size(1024, 768),
};

Future<void> shoot(WidgetTester tester, String name, Size size, Scene scene) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  final mic = FakeMic();
  await tester.pumpWidget(
    ParchordApp(
      source: mic,
      speaker: SilentSpeaker(),
      store: _practiceStore(running: name.startsWith('practice-running')),
      now: DateTime(2026, 12, 11, 21),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await scene(tester, mic);
  await expectLater(find.byType(ParchordApp), matchesGoldenFile('$_out/$name.png'));
  // Let animations and timers finish before the next scene.
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

/// A few weeks of made-up practice, so the practice screen has something to
/// show: a six-day streak and eleven minutes so far today.
MemoryStore _practiceStore({required bool running}) {
  final days = <String, int>{};
  final today = DateTime(2026, 12, 11);
  const pattern = [0, 1500, 900, 0, 2400, 600, 1200, 1800, 0, 0, 900, 2100, 300, 1500];
  for (var i = 1; i < 80; i++) {
    final d = DateTime(today.year, today.month, today.day - i);
    final s = i <= 5 ? [1500, 960, 2100, 1200, 700][i - 1] : pattern[i % pattern.length];
    if (i > 5 && i < 7) continue;
    if (s > 0) days[PracticeLog.keyOf(d)] = s;
  }
  days[PracticeLog.keyOf(today)] = 11 * 60;
  return MemoryStore({
    PracticeLog.fileName: jsonEncode({
      'goal': 20,
      'days': days,
      if (running) 'startedAt': DateTime(2026, 12, 11, 20, 52, 26).toIso8601String(),
    }),
  });
}

Future<void> tap(WidgetTester t, Finder f, {int ms = 700}) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f, warnIfMissed: false);
  for (var i = 0; i < ms ~/ 50; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

final scenes = <String, Scene>{
  'home': (t, mic) async {},
  'tuner-idle': (t, mic) async => tap(t, find.bySemanticsLabel('Tune')),
  'tuner-flat': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Tune'));
    for (var i = 0; i < 16; i++) {
      mic.controller.add(pluck(detune(110, -18), length: 1024, offset: i * 1024));
      await t.pump(const Duration(milliseconds: 23));
    }
    await t.pump(const Duration(milliseconds: 200));
  },
  'tuner-intune': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Tune'));
    for (var i = 0; i < 30; i++) {
      mic.controller.add(pluck(146.83, length: 1024, offset: i * 1024));
      await t.pump(const Duration(milliseconds: 23));
    }
    await t.pump(const Duration(milliseconds: 200));
  },
  'chords': (t, mic) async => tap(t, find.bySemanticsLabel('Chords')),
  'chords-bm7': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Chords'));
    await tap(t, find.bySemanticsLabel('B'));
    await tap(t, find.bySemanticsLabel('minor seventh'));
  },
  'chords-fsharp-notes': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Chords'));
    await tap(t, find.bySemanticsLabel(RegExp(r'^F♯')));
    await tap(t, find.bySemanticsLabel('Show notes on the dots'));
    await tap(t, find.byTooltip('Next shape'));
  },
  'chords-mid-slide': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Chords'));
    await t.tap(find.byTooltip('Next shape'));
    await t.pump(const Duration(milliseconds: 120));
  },
  'chords-strum': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Chords'));
    await tap(t, find.bySemanticsLabel('G'));
    await t.tap(find.bySemanticsLabel(RegExp('^G major,')));
    await t.pump(const Duration(milliseconds: 160));
    await t.pump(const Duration(milliseconds: 16));
  },
  'metronome': (t, mic) async => tap(t, find.bySemanticsLabel('Tempo')),
  'metronome-playing': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Tempo'));
    await tap(t, find.bySemanticsLabel('Beat 3, normal'));
    await tap(t, find.bySemanticsLabel('Eighths'));
    await tap(t, find.bySemanticsLabel('Start'), ms: 300);
  },
  'chords-capo': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Chords'));
    await tap(t, find.bySemanticsLabel('A'));
    await tap(t, find.byTooltip('Capo up a fret'));
    await tap(t, find.byTooltip('Capo up a fret'));
    await t.drag(find.byType(SingleChildScrollView).last, const Offset(0, 400));
    await t.pump(const Duration(milliseconds: 600));
  },
  'tunings': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Tune'));
    await tap(t, find.bySemanticsLabel(RegExp('^Tuning:')));
  },
  'scales': (t, mic) async => tap(t, find.bySemanticsLabel(RegExp(r'^Scales\.'))),
  'scales-playing': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Scales\.')));
    await tap(t, find.bySemanticsLabel('Play the scale up and down'), ms: 1250);
  },
  'scales-degrees': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Scales\.')));
    await tap(t, find.bySemanticsLabel('C'));
    await tap(t, find.bySemanticsLabel('Major'));
    await tap(t, find.bySemanticsLabel('Show degrees on the dots'));
  },
  'progressions': (t, mic) async => tap(t, find.bySemanticsLabel(RegExp(r'^Progressions\.'))),
  'progressions-playing': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Progressions\.')));
    await tap(t, find.bySemanticsLabel('Andalusian'));
    await tap(t, find.bySemanticsLabel('Play the progression'), ms: 3400);
  },
  'practice': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Practice\.')), ms: 900);
  },
  'practice-running': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Practice\.')), ms: 2500);
  },
  'settings': (t, mic) async => tap(t, find.byTooltip('Settings')),
  'find': (t, mic) async {
    await tap(t, find.bySemanticsLabel('Chords'));
    await tap(t, find.byTooltip('Find a chord'));
    await t.enterText(find.byType(EditableText), 'F#m7');
    await t.pump(const Duration(milliseconds: 300));
  },
};

void main() {
  setUpAll(() async {
    await _font('InterTight', [
      'assets/fonts/InterTight-Regular.ttf',
      'assets/fonts/InterTight-Medium.ttf',
    ]);
    await _font('Accidentals', ['assets/fonts/NotoMusic-Accidentals.ttf']);
    final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
    final icons = '$sdk/artifacts/material_fonts/MaterialIcons-Regular.otf';
    if (File(icons).existsSync()) await _font('MaterialIcons', [icons]);
  });

  final only = Platform.environment['SHOTS'];
  for (final e in scenes.entries) {
    for (final s in sizes.entries) {
      final name = '${e.key}-${s.key}';
      if (only != null && !RegExp(only).hasMatch(name)) continue;
      if (s.key != 'phone' &&
          !const {
            'home',
            'tuner-intune',
            'chords',
            'chords-bm7',
            'metronome',
            'scales',
            'progressions',
            'practice',
          }.contains(e.key)) {
        continue;
      }
      testWidgets(name, (t) => shoot(t, name, s.value, e.value));
    }
  }
}
