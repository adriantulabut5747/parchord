// Renders every screen to PNG with the real font, for design reviews.
//
// Run from app/:  flutter test tool/screens_test.dart --update-goldens
// Pictures land in ../../shots (outside the repo).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parchord/app.dart';
import 'package:parchord/practice/practice_log.dart';
import 'package:parchord/recorder/wav.dart';
import 'package:parchord/storage/store.dart';
import 'package:parchord/audio/speaker.dart';
import 'package:parchord/splitter/splitter_engine.dart';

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

/// The splitter each scene sees; splitter scenes set it up by name.
late FakeSplitterEngine splitter;

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

FakeSplitterEngine _splitterFor(String name) {
  // A made-up outline: drums steady after a quiet intro, bass with them,
  // guitar all the way, vocals in verses and choruses with gaps between.
  List<List<double>> peaks(int seed) {
    final r = math.Random(seed);
    double n(double base) => (base + r.nextDouble() * 0.18).clamp(0.0, 1.0);
    return [for (var i = 0; i < 240; i++) i < 24 ? 0.02 : n(i.isEven ? 0.62 : 0.5)].let(
      (drums) => [
        drums,
        [for (var i = 0; i < 240; i++) i < 24 ? 0.01 : n(0.34 + 0.1 * math.sin(i / 6))],
        [for (var i = 0; i < 240; i++) n(0.3 + 0.18 * math.sin(i / 17).abs())],
        [
          for (var i = 0; i < 240; i++)
            (i < 30 || (i > 100 && i < 118) || i > 214) ? 0.01 : n(0.42 + 0.2 * math.sin(i / 9)),
        ],
      ],
    );
  }

  SplitSong song(String id, String title, double seconds, int mb, int day) => SplitSong(
    id: id,
    title: title,
    seconds: seconds,
    created: DateTime(2026, 12, day),
    bytes: mb * 1000000,
    peaks: peaks(day),
  );
  final songs = [
    song('a', 'Wonderwall', 258, 182, 12),
    song('b', 'Blackbird', 141, 99, 11),
    song('c', 'Hotel California, live at the Forum', 410, 289, 10),
  ];
  if (name.startsWith('splitter-setup') || name.startsWith('splitter-downloading')) {
    return FakeSplitterEngine();
  }
  if (name.startsWith('splitter-first')) return FakeSplitterEngine(modelReady: true);
  return FakeSplitterEngine(modelReady: true, songs: songs);
}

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
  splitter = _splitterFor(name);
  await tester.pumpWidget(
    ParchordApp(
      source: mic,
      speaker: SilentSpeaker(),
      store: _practiceStore(running: name.startsWith('practice-running')),
      now: DateTime(2026, 12, 11, 21),
      splitter: splitter,
      splitterAppOnly: name.startsWith('splitter-web'),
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
  List<double> wave(int seed, double fill) {
    final r = math.Random(seed);
    return [
      for (var i = 0; i < 48; i++)
        (i / 48 < fill)
            ? ((0.25 + 0.6 * math.exp(-(i % 8) / 3)) * (0.7 + 0.3 * r.nextDouble()) * 100).round() /
                  100
            : 0.02,
    ];
  }

  Map<String, Object> take(int n, DateTime at, double secs, int seed) => {
    'id': 'take-${at.microsecondsSinceEpoch}',
    'name': 'Take $n',
    'created': at.toIso8601String(),
    'length': (secs * 44100).round(),
    'rate': 44100,
    'peaks': wave(seed, 0.94),
  };
  final store = MemoryStore({
    'menu.json': jsonEncode({
      'recent': ['tuner', 'chords', 'looper'],
      'favourites': ['tuner', 'chords', 'metronome', 'scales'],
    }),
    'takes.json': jsonEncode([
      take(3, DateTime(2026, 12, 11, 20, 41), 74.2, 3),
      take(2, DateTime(2026, 12, 10, 22, 8), 31.6, 2),
      take(1, DateTime(2026, 12, 9, 19, 15), 12.9, 1),
    ]),
    PracticeLog.fileName: jsonEncode({
      'goal': 20,
      'days': days,
      if (running) 'startedAt': DateTime(2026, 12, 11, 20, 52, 26).toIso8601String(),
    }),
  });
  final first = take(2, DateTime(2026, 12, 10, 22, 8), 31.6, 2);
  final audio = Float32List(4410 * 40);
  for (var i = 0; i < 40; i++) {
    audio.setAll(i * 4410, _strum(i));
  }
  store.blobs['${first['id']}.wav'] = encodeWav(audio, 44100);
  return store;
}

/// A strummed chord every half second, in 100 ms chunks.
Float32List _strum(int i) {
  final out = Float32List(4410);
  final r = math.Random(i);
  for (var k = 0; k < out.length; k++) {
    final t = (i * 4410 + k) / 44100;
    final since = t % 0.5;
    final env = math.exp(-since * 7) * (0.45 + 0.2 * math.sin(i * 1.7));
    out[k] = env * (math.sin(2 * math.pi * 196 * t) * 0.6 + (r.nextDouble() * 2 - 1) * 0.4);
  }
  return out;
}

Future<void> feed(WidgetTester t, FakeMic mic, int chunks) async {
  for (var i = 0; i < chunks; i++) {
    mic.controller.add(_strum(i));
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tap(WidgetTester t, Finder f, {int ms = 700}) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f, warnIfMissed: false);
  for (var i = 0; i < ms ~/ 50; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Opens a tool in the Tools tab.
Future<void> tool(WidgetTester t, String name) async {
  await tap(t, find.bySemanticsLabel('Tools'));
  await tap(t, find.bySemanticsLabel(name));
}

final scenes = <String, Scene>{
  'menu': (t, mic) async {},
  'menu-tools': (t, mic) async {
    await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, -560));
    await t.pump(const Duration(milliseconds: 600));
  },
  'tuner-idle': (t, mic) async => tool(t, 'Tuner'),
  'tuner-flat': (t, mic) async {
    await tool(t, 'Tuner');
    for (var i = 0; i < 16; i++) {
      mic.controller.add(pluck(detune(110, -18), length: 1024, offset: i * 1024));
      await t.pump(const Duration(milliseconds: 23));
    }
    await t.pump(const Duration(milliseconds: 200));
  },
  'tuner-intune': (t, mic) async {
    await tool(t, 'Tuner');
    for (var i = 0; i < 30; i++) {
      mic.controller.add(pluck(146.83, length: 1024, offset: i * 1024));
      await t.pump(const Duration(milliseconds: 23));
    }
    await t.pump(const Duration(milliseconds: 200));
  },
  'chords': (t, mic) async => tool(t, 'Chords'),
  'chords-bm7': (t, mic) async {
    await tool(t, 'Chords');
    await tap(t, find.bySemanticsLabel('B'));
    await tap(t, find.bySemanticsLabel('minor seventh'));
  },
  'chords-fsharp-notes': (t, mic) async {
    await tool(t, 'Chords');
    await tap(t, find.bySemanticsLabel(RegExp(r'^F♯')));
    await tap(t, find.bySemanticsLabel('Show notes on the dots'));
    await tap(t, find.byTooltip('Next shape'));
  },
  'chords-mid-slide': (t, mic) async {
    await tool(t, 'Chords');
    await t.tap(find.byTooltip('Next shape'));
    await t.pump(const Duration(milliseconds: 120));
  },
  'chords-strum': (t, mic) async {
    await tool(t, 'Chords');
    await tap(t, find.bySemanticsLabel('G'));
    await t.tap(find.bySemanticsLabel(RegExp('^G major,')));
    await t.pump(const Duration(milliseconds: 160));
    await t.pump(const Duration(milliseconds: 16));
  },
  'metronome': (t, mic) async => tool(t, 'Metronome'),
  'metronome-playing': (t, mic) async {
    await tool(t, 'Metronome');
    await tap(t, find.bySemanticsLabel('Beat 3, normal'));
    await tap(t, find.bySemanticsLabel('Eighths'));
    await tap(t, find.bySemanticsLabel('Start'), ms: 300);
  },
  'chords-capo': (t, mic) async {
    await tool(t, 'Chords');
    await tap(t, find.bySemanticsLabel('A'));
    await tap(t, find.byTooltip('Capo up a fret'));
    await tap(t, find.byTooltip('Capo up a fret'));
    await t.drag(find.byType(SingleChildScrollView).last, const Offset(0, 400));
    await t.pump(const Duration(milliseconds: 600));
  },
  'tunings': (t, mic) async {
    await tool(t, 'Tuner');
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
  'recorder': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Recorder\.')), ms: 900);
  },
  'recorder-recording': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Recorder\.')), ms: 900);
    await tap(t, find.bySemanticsLabel('Start recording'), ms: 100);
    await feed(t, mic, 72);
  },
  'recorder-playing': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Recorder\.')), ms: 900);
    await tap(t, find.byTooltip('Loop Take 2'), ms: 100);
  },
  'looper': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Looper\.')), ms: 900);
  },
  'looper-recording': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Looper\.')), ms: 900);
    await tap(t, find.bySemanticsLabel('Start recording'), ms: 100);
    await feed(t, mic, 27);
  },
  'looper-dub': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Looper\.')), ms: 900);
    await tap(t, find.bySemanticsLabel('Start recording'), ms: 100);
    await feed(t, mic, 40);
    await tap(t, find.bySemanticsLabel('Close the loop'), ms: 300);
    await tap(t, find.bySemanticsLabel('Record a layer'), ms: 100);
    await feed(t, mic, 42);
    await tap(t, find.bySemanticsLabel('Record a layer'), ms: 100);
    await feed(t, mic, 22);
  },
  'splitter-web': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Splitter\.')), ms: 900);
  },
  'splitter-setup': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Splitter\.')), ms: 900);
  },
  'splitter-downloading': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Splitter\.')), ms: 900);
    await tap(t, find.bySemanticsLabel('Get the model'), ms: 50);
    splitter.send({'type': 'model', 'received': 61000000, 'total': 165612636});
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  },
  'splitter-first': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Splitter\.')), ms: 900);
  },
  'splitter-songs': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Splitter\.')), ms: 900);
  },
  'splitter-splitting': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Splitter\.')), ms: 900);
    splitter.nextPick = const PickedSong(path: '/cache/song.mp3', title: 'Under the Bridge');
    await tap(t, find.bySemanticsLabel('Pick a song'), ms: 50);
    splitter.send({'type': 'progress', 'id': 'd', 'progress': 0.37, 'stage': 'splitting'});
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  },
  'splitter-mixer': (t, mic) async {
    await tap(t, find.bySemanticsLabel(RegExp(r'^Splitter\.')), ms: 900);
    await tap(t, find.bySemanticsLabel(RegExp(r'^Open Wonderwall')), ms: 600);
    await tap(t, find.bySemanticsLabel('Play along without Guitar & more'), ms: 100);
    await tap(t, find.bySemanticsLabel('Forward 5 seconds'), ms: 0);
    for (var i = 0; i < 9; i++) {
      await tap(t, find.bySemanticsLabel('Forward 5 seconds'), ms: 0);
    }
    await tap(t, find.bySemanticsLabel('Loop from here'), ms: 0);
    for (var i = 0; i < 4; i++) {
      await tap(t, find.bySemanticsLabel('Forward 5 seconds'), ms: 0);
    }
    await tap(t, find.text("Tap at the loop's end"), ms: 300);
  },
  'settings': (t, mic) async => tap(t, find.byTooltip('Settings')),
  'settings-more': (t, mic) async {
    await tap(t, find.byTooltip('Settings'));
    await t.drag(find.byType(SingleChildScrollView).last, const Offset(0, -500));
    await t.pump(const Duration(milliseconds: 600));
  },
  'simulator': (t, mic) async => tap(t, find.bySemanticsLabel('Simulator')),
  'player': (t, mic) async => tap(t, find.bySemanticsLabel('Player')),
  'splitter-tab': (t, mic) async => tap(t, find.bySemanticsLabel('Splitter'), ms: 900),
  'find': (t, mic) async {
    await tool(t, 'Chords');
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
            'menu',
            'menu-tools',
            'tuner-intune',
            'chords',
            'chords-bm7',
            'metronome',
            'scales',
            'progressions',
            'practice',
            'recorder',
            'looper',
            'splitter-songs',
            'splitter-mixer',
          }.contains(e.key)) {
        continue;
      }
      testWidgets(name, (t) => shoot(t, name, s.value, e.value));
    }
  }
}
