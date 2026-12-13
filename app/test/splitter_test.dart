import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parchord/app.dart';
import 'package:parchord/audio/speaker.dart';
import 'package:parchord/splitter/splitter_controller.dart';
import 'package:parchord/splitter/splitter_engine.dart';
import 'package:parchord/storage/store.dart';
import 'package:parchord/theme/parchord_theme.dart';

import 'fake_mic.dart';

SplitSong song(String id, String title, {double seconds = 200}) => SplitSong(
  id: id,
  title: title,
  seconds: seconds,
  created: DateTime(2026, 12, 12),
  bytes: 70000000,
);

void main() {
  setUpAll(() => PcFonts.useBundledFont = false);

  group('controller', () {
    test('downloads the model and follows its progress', () async {
      final engine = FakeSplitterEngine();
      final c = SplitterController(engine: engine);
      await c.init();
      expect(c.model, ModelState.missing);

      await c.download();
      expect(engine.calls, contains('downloadModel'));
      engine.send({'type': 'model', 'received': 50000000, 'total': 165612636});
      await pumpEventQueue();
      expect(c.model, ModelState.downloading);
      expect(c.received, 50000000);

      engine.send({'type': 'modelChecking'});
      await pumpEventQueue();
      expect(c.model, ModelState.checking);
      engine.modelReady = true;
      engine.send({'type': 'modelReady'});
      await pumpEventQueue();
      expect(c.model, ModelState.ready);
      c.dispose();
    });

    test('a failed check explains itself', () async {
      final engine = FakeSplitterEngine();
      final c = SplitterController(engine: engine);
      await c.init();
      engine.send({
        'type': 'modelError',
        'message': "The downloaded file didn't match. Try again.",
      });
      await pumpEventQueue();
      expect(c.model, ModelState.missing);
      expect(c.modelError, contains("didn't match the real model"));
      c.dispose();
    });

    test('splits a picked song, then opens it in the mixer', () async {
      final engine = FakeSplitterEngine(modelReady: true);
      final c = SplitterController(engine: engine);
      await c.init();

      await c.pickAndSplit();
      expect(engine.calls, contains('startSplit Wonderwall'));
      expect(c.splitting, isTrue);
      expect(c.jobTitle, 'Wonderwall');

      engine.send({'type': 'progress', 'id': 'song-1', 'progress': 0.42, 'stage': 'splitting'});
      await pumpEventQueue();
      expect(c.jobProgress, 0.42);
      expect(c.jobStage, 'splitting');

      engine.songs.add(song('song-1', 'Wonderwall', seconds: 10));
      engine.send({'type': 'done', 'id': 'song-1', 'seconds': 10.0});
      await pumpEventQueue();
      expect(c.splitting, isFalse);
      expect(c.songs.single.title, 'Wonderwall');
      expect(c.open?.id, 'song-1');
      expect(c.frames, 441000);
      c.dispose();
    });

    test('picking nothing starts nothing', () async {
      final engine = FakeSplitterEngine(modelReady: true)..nextPick = null;
      final c = SplitterController(engine: engine);
      await c.init();
      await c.pickAndSplit();
      expect(c.splitting, isFalse);
      expect(engine.calls.where((x) => x.startsWith('startSplit')), isEmpty);
      c.dispose();
    });

    test('a split error is shown, a cancel is not', () async {
      final engine = FakeSplitterEngine(modelReady: true);
      final c = SplitterController(engine: engine);
      await c.init();
      await c.pickAndSplit();
      engine.send({'type': 'error', 'id': 'song-1', 'code': 'cancelled', 'message': 'Stopped'});
      await pumpEventQueue();
      expect(c.splitting, isFalse);
      expect(c.splitError, isNull);

      engine.running = false;
      await c.pickAndSplit();
      engine.send({'type': 'error', 'id': 'song-1', 'code': 'unreadable', 'message': 'x'});
      await pumpEventQueue();
      expect(c.splitError, contains("can't be read"));
      c.dismissError();
      expect(c.splitError, isNull);
      c.dispose();
    });

    test('picks up a split that ran while the screen was closed', () async {
      final engine = FakeSplitterEngine(modelReady: true)
        ..running = true
        ..last = {'type': 'progress', 'id': 'abc', 'progress': 0.7, 'stage': 'splitting'};
      final c = SplitterController(engine: engine);
      await c.init();
      expect(c.splitting, isTrue);
      expect(c.jobProgress, 0.7);
      c.dispose();
    });

    test('shows how a split ended while the screen was closed', () async {
      final engine = FakeSplitterEngine(modelReady: true)
        ..last = {'type': 'error', 'id': 'abc', 'code': 'memory', 'message': 'x'};
      final c = SplitterController(engine: engine);
      await c.init();
      expect(c.splitError, contains('ran out of memory'));
      expect(engine.last, isNull);
      c.dispose();
    });

    test('mute, solo and play-along set the gains', () async {
      final engine = FakeSplitterEngine(modelReady: true, songs: [song('a', 'Song A')]);
      final c = SplitterController(engine: engine);
      await c.init();
      await c.openSong(c.songs.single);
      expect(engine.gains, [1, 1, 1, 1]);

      await c.setVolume(Stem.bass, 0.5);
      expect(engine.gains, [1, 0.5, 1, 1]);
      await c.toggleMute(Stem.vocals);
      expect(engine.gains, [1, 0.5, 1, 0]);
      await c.toggleSolo(Stem.other);
      expect(engine.gains, [0, 0, 1, 0]);
      await c.toggleSolo(Stem.drums);
      expect(engine.gains, [1, 0, 1, 0]);

      await c.playAlongWithout(Stem.other);
      expect(engine.gains, [1, 0.5, 0, 1]);
      c.dispose();
    });

    test('plays, seeks, nudges and loops', () async {
      final engine = FakeSplitterEngine(
        modelReady: true,
        songs: [song('a', 'Song A', seconds: 100)],
      );
      final c = SplitterController(engine: engine);
      await c.init();
      await c.openSong(c.songs.single);

      await c.togglePlay();
      expect(engine.playing, isTrue);
      await c.seek(0.5);
      expect(engine.position, 50 * 44100);
      await c.nudge(-5);
      expect(engine.position, 45 * 44100);

      await c.tapLoop();
      expect(c.loopStart, 45 * 44100);
      engine.position = 53 * 44100;
      await c.refreshPosition();
      await c.tapLoop();
      expect(engine.loop, (45 * 44100, 53 * 44100));
      expect(engine.position, 45 * 44100);
      await c.tapLoop();
      expect(engine.loop, (-1, -1));
      expect(c.loopStart, isNull);

      await c.togglePlay();
      expect(engine.playing, isFalse);
      c.dispose();
      expect(engine.calls, contains('playerRelease'));
    });

    test('deleting the open song closes it', () async {
      final engine = FakeSplitterEngine(modelReady: true, songs: [song('a', 'Song A')]);
      final c = SplitterController(engine: engine);
      await c.init();
      await c.openSong(c.songs.single);
      await c.deleteSong(c.songs.single);
      expect(c.open, isNull);
      expect(c.songs, isEmpty);
      expect(engine.calls, containsAllInOrder(['playerRelease', 'deleteSplit a']));
      c.dispose();
    });
  });

  group('screen', () {
    Future<void> openSplitter(
      WidgetTester tester, {
      SplitterEngine? engine,
      bool web = false,
    }) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ParchordApp(
          source: FakeMic(),
          speaker: SilentSpeaker(),
          store: MemoryStore(),
          now: DateTime(2026, 12, 12, 20),
          splitter: engine,
          splitterAppOnly: web,
        ),
      );
      await tester.pump();
      final row = find.bySemanticsLabel(RegExp(r'^Splitter\.'));
      await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
      await tester.pump();
      await tester.tap(row);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('the web preview says the splitter is in the app', (tester) async {
      await openSplitter(tester, web: true);
      expect(find.text('The splitter lives in the app'), findsOneWidget);
      expect(find.textContaining('Android app only'), findsOneWidget);
    });

    testWidgets('the Menu marks the splitter as app only on the web', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ParchordApp(
          source: FakeMic(),
          speaker: SilentSpeaker(),
          store: MemoryStore(),
          splitterAppOnly: true,
        ),
      );
      await tester.pump();
      expect(find.text('App only'), findsOneWidget);
    });

    testWidgets('asks for the model, then downloads it', (tester) async {
      final engine = FakeSplitterEngine();
      await openSplitter(tester, engine: engine);
      expect(find.text('Split any song into its parts'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Get the model'));
      await tester.pump();
      engine.send({'type': 'model', 'received': 83000000, 'total': 165612636});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Downloading the model'), findsOneWidget);
      expect(find.textContaining('83 MB of 166 MB'), findsOneWidget);

      await tester.tap(find.text('Stop the download'));
      await tester.pump();
      expect(engine.calls, contains('cancelDownload'));
      engine.send({'type': 'modelStopped'});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('splits a song and mixes its parts', (tester) async {
      final engine = FakeSplitterEngine(modelReady: true);
      await openSplitter(tester, engine: engine);
      expect(find.text('Split your first song'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Pick a song'));
      await tester.pump();
      engine.send({'type': 'progress', 'id': 'song-1', 'progress': 0.5, 'stage': 'splitting'});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Pulling the parts apart, 50%'), findsOneWidget);
      expect(find.textContaining('Splitting Wonderwall'), findsOneWidget);

      engine.songs.add(song('song-1', 'Wonderwall'));
      engine.send({'type': 'done', 'id': 'song-1', 'seconds': 200.0});
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Wonderwall'), findsOneWidget);
      expect(find.text('Guitar & more'), findsWidgets);
      expect(find.text('3:20'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Mute Vocals'));
      await tester.pump();
      expect(engine.gains, [1, 1, 1, 0]);
      await tester.tap(find.bySemanticsLabel('Solo Bass'));
      await tester.pump();
      expect(engine.gains, [0, 1, 0, 0]);

      await tester.tap(find.bySemanticsLabel('Play'));
      await tester.pump();
      expect(engine.playing, isTrue);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.bySemanticsLabel('Pause'));
      await tester.pump();
      expect(engine.playing, isFalse);

      await tester.tap(find.text('All songs'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Split another song'), findsOneWidget);
      expect(find.text('Your songs'), findsOneWidget);
    });

    testWidgets('deletes a song after asking', (tester) async {
      final engine = FakeSplitterEngine(modelReady: true, songs: [song('a', 'Song A')]);
      await openSplitter(tester, engine: engine);
      await tester.tap(find.byTooltip('Delete Song A'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Song A?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(engine.calls, contains('deleteSplit a'));
      expect(find.text('Song A'), findsNothing);
    });
  });
}
