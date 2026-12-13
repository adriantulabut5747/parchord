import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parchord/app.dart';
import 'package:parchord/audio/mic.dart';
import 'package:parchord/audio/speaker.dart';
import 'package:parchord/practice/practice_log.dart';
import 'package:parchord/storage/store.dart';
import 'package:parchord/theme/parchord_theme.dart';

import 'fake_mic.dart';
import 'signals.dart';

void main() {
  setUpAll(() => PcFonts.useBundledFont = false);

  Future<void> pumpApp(WidgetTester tester, FakeMic mic) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ParchordApp(source: mic, speaker: SilentSpeaker(), now: DateTime(2026, 12, 11, 20)),
    );
    await tester.pump();
  }

  /// Taps a tool in the Tools tab's row, scrolling it into view first.
  Future<void> chip(WidgetTester tester, String name) async {
    await tester.ensureVisible(find.bySemanticsLabel(name));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel(name));
    await tester.pump();
  }

  testWidgets('opens on the Menu with the greeting and every tool', (tester) async {
    final mic = FakeMic();
    await pumpApp(tester, mic);
    expect(find.text('Good evening. Hum is warmed up.'), findsOneWidget);
    final menu = tester.getSemantics(find.bySemanticsLabel('Menu'));
    expect(menu.flagsCollection.isSelected, ui.Tristate.isTrue);
    for (final tab in ['Tools', 'Splitter', 'Simulator', 'Player']) {
      expect(find.bySemanticsLabel(tab), findsOneWidget);
    }
    expect(find.bySemanticsLabel(RegExp(r'^Practice today: 0 of 15 minutes')), findsOneWidget);
    expect(find.bySemanticsLabel('Favourite: Tuner'), findsOneWidget);
    expect(find.text('Recent'), findsNothing, reason: 'nothing opened yet');
    for (final name in ['Tuner', 'Chords', 'Metronome', 'Scales', 'Progressions', 'Practice']) {
      expect(find.bySemanticsLabel(RegExp('^$name\\. .* Ready\$')), findsOneWidget);
    }
    for (final name in ['Recorder', 'Looper', 'Splitter', 'Simulator', 'Player']) {
      expect(find.bySemanticsLabel(RegExp('^$name\\.')), findsOneWidget);
    }
    expect(find.bySemanticsLabel(RegExp(r'^Simulator\. .* Coming soon$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Player\. .* Coming soon$')), findsOneWidget);
    expect(mic.listens, 0, reason: 'the microphone stays off on the Menu');
  });

  testWidgets('the bottom bar: Simulator and Player say soon, back returns to the Menu', (
    tester,
  ) async {
    await pumpApp(tester, FakeMic());
    await tester.tap(find.bySemanticsLabel('Simulator'));
    await tester.pump();
    expect(find.text('Simulator'), findsWidgets);
    expect(find.text('Soon'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Player'));
    await tester.pump();
    expect(find.textContaining('lyrics and chords'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Splitter'));
    await tester.pump(const Duration(milliseconds: 300));
    final splitter = tester.getSemantics(find.bySemanticsLabel('Splitter'));
    expect(splitter.flagsCollection.isSelected, ui.Tristate.isTrue);

    // The phone's back button goes to the Menu before it leaves the app.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Every tool'), findsOneWidget);
  });

  testWidgets('a star keeps a tool in the favourites, and opened tools show as recent', (
    tester,
  ) async {
    final store = MemoryStore();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ParchordApp(
        source: FakeMic(),
        speaker: SilentSpeaker(),
        store: store,
        now: DateTime(2026, 12, 11, 20),
      ),
    );
    await tester.pump();
    final star = find.byTooltip('Add Progressions to favourites');
    await Scrollable.ensureVisible(tester.element(star), alignment: 0.5);
    await tester.pump();
    await tester.tap(star);
    await tester.pump();
    expect(find.bySemanticsLabel('Favourite: Progressions'), findsOneWidget);
    expect(find.byTooltip('Remove Progressions from favourites'), findsOneWidget);
    expect(store.files['menu.json'], contains('progressions'));

    final row = find.bySemanticsLabel(RegExp(r'^Looper\.'));
    await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
    await tester.pump();
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Stomp to record'), findsOneWidget);
    final looper = tester.getSemantics(find.bySemanticsLabel('Looper'));
    expect(looper.flagsCollection.isSelected, ui.Tristate.isTrue);

    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Recent: Looper'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Recent: Looper'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Stomp to record'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the microphone is on only while the tuner is on screen', (tester) async {
    final mic = FakeMic();
    await pumpApp(tester, mic);
    await tester.tap(find.bySemanticsLabel('Favourite: Chords'));
    await tester.pump();
    expect(mic.listens, 0);
    await chip(tester, 'Tuner');
    await tester.pump();
    expect(mic.listens, 1);
    expect(mic.controller.hasListener, isTrue);
    await chip(tester, 'Metronome');
    expect(mic.controller.hasListener, isFalse);
    await chip(tester, 'Tuner');
    await tester.pump();
    expect(mic.controller.hasListener, isTrue);
    await tester.tap(find.bySemanticsLabel('Simulator'));
    await tester.pump();
    expect(mic.controller.hasListener, isFalse);
    // Back to Tools opens the tuner where it was, and the microphone with it.
    await tester.tap(find.bySemanticsLabel('Tools'));
    await tester.pump();
    await tester.pump();
    expect(mic.controller.hasListener, isTrue);
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Tune up opens the tuner and starts the microphone', (tester) async {
    final mic = FakeMic();
    await pumpApp(tester, mic);
    await tester.ensureVisible(find.bySemanticsLabel('Tune up'));
    await tester.tap(find.bySemanticsLabel('Tune up'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Standard · E A D G B E'), findsOneWidget);
    expect(find.text('Pluck a string'), findsOneWidget);
    expect(mic.listens, 1);

    // Play a flat A string.
    for (var i = 0; i < 14; i++) {
      mic.controller.add(pluck(detune(110, -20), length: 1024, offset: i * 1024));
      await tester.pump(const Duration(milliseconds: 23));
    }
    expect(find.textContaining('cents flat'), findsOneWidget);
    expect(find.text('Tighten A2 slowly, then pluck again.'), findsOneWidget);

    // Leaving the tuner stops the microphone.
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pump();
    expect(mic.controller.hasListener, isFalse);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('asks for the microphone on the tuner', (tester) async {
    final mic = FakeMic(initial: MicPermission.notGranted);
    await pumpApp(tester, mic);
    await tester.tap(find.bySemanticsLabel('Tools'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Microphone is off'), findsOneWidget);
    await tester.ensureVisible(find.text('Allow microphone'));
    await tester.tap(find.text('Allow microphone'));
    await tester.pump();
    await tester.pump();
    expect(mic.listens, 1);
    expect(find.text('Pluck a string'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('tuning sheet switches to drop D', (tester) async {
    final mic = FakeMic();
    await pumpApp(tester, mic);
    await tester.tap(find.bySemanticsLabel('Tools'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel(RegExp('^Tuning: Standard')));
    await tester
        .pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 5),
        )
        .catchError((_) => 0);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Drop D'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Drop D · D A D G B E'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the hamburger holds settings and keeps them on the phone', (tester) async {
    final store = MemoryStore();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Future<void> open() async {
      await tester.pumpWidget(
        ParchordApp(
          source: FakeMic(),
          speaker: SilentSpeaker(),
          store: store,
          now: DateTime(2026, 12, 11, 20),
        ),
      );
      await tester.pump();
    }

    await open();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('A4 = 440 Hz'), findsOneWidget);
    expect(find.text('Reset to 440 Hz'), findsOneWidget);
    expect(find.text('Every tool'), findsOneWidget, reason: 'the sheet sits over the Menu');

    await tester.ensureVisible(find.bySemanticsLabel('Drop D'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Drop D'));
    await tester.pump();
    expect(store.files['settings.json'], contains('drop-d'));

    final longer = find.byTooltip('Longer daily goal');
    await tester.ensureVisible(longer);
    await tester.pump();
    await tester.tap(longer);
    await tester.pump();
    expect(find.bySemanticsLabel('Daily goal 20 minutes'), findsOneWidget);
    expect(store.files[PracticeLog.fileName], contains('"goal":20'));
    await tester.ensureVisible(find.text('Privacy'));
    expect(find.textContaining('The microphone is on only while'), findsOneWidget);

    // Opened again, the tuner starts on Drop D.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await open();
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Tools'));
    await tester.pump();
    expect(find.text('Drop D · D A D G B E'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('chords: pick a chord, switch shapes, find one and strum it', (tester) async {
    final mic = FakeMic();
    final speaker = SilentSpeaker();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ParchordApp(source: mic, speaker: speaker, now: DateTime(2026, 12, 11, 20)),
    );
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Favourite: Chords'));
    await tester.pumpAndSettle();
    expect(find.textContaining('C major', findRichText: true), findsOneWidget);
    expect(mic.listens, 0, reason: 'chords never use the microphone');

    // Pick A minor.
    await tester.ensureVisible(find.bySemanticsLabel('A'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('A'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.bySemanticsLabel('minor'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('minor'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A minor', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^A minor, Open')), findsOneWidget);

    // The next shape moves up the neck.
    await tester.ensureVisible(find.byTooltip('Next shape'));
    await tester.tap(find.byTooltip('Next shape'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^A minor, Open')), findsNothing);

    // A capo keeps the chord and moves the shape: A minor at capo 5 is an
    // E minor shape.
    await tester.ensureVisible(find.byTooltip('Capo up a fret'));
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byTooltip('Capo up a fret'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Capo 5'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^A minor, Em shape, capo 5')), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byTooltip('Capo down a fret'));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // Find a chord by name.
    await tester.ensureVisible(find.byTooltip('Find a chord'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Find a chord'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Bbmaj7');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.textContaining('B flat major seventh', findRichText: true), findsOneWidget);

    // Tapping the neck strums it.
    await tester.tap(find.bySemanticsLabel(RegExp('^B flat major seventh,')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(speaker.played, hasLength(1));
    await tester.pumpAndSettle();
  });

  testWidgets('the metronome starts, stops and takes tapped tempo', (tester) async {
    final speaker = SilentSpeaker();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ParchordApp(source: FakeMic(), speaker: speaker, now: DateTime(2026, 12, 11, 20)),
    );
    await tester.pump();
    await tester.ensureVisible(find.bySemanticsLabel('Favourite: Metronome'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Favourite: Metronome'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('96'), findsOneWidget);
    expect(find.textContaining('Moderato', findRichText: true), findsOneWidget);

    await tester.tap(find.byTooltip('Faster'));
    await tester.pump();
    expect(find.text('97'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Start'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(speaker.looping, isNotNull);
    await tester.tap(find.bySemanticsLabel('Beat 2, normal'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.bySemanticsLabel('Beat 2, silent'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Stop'));
    await tester.pump();
    expect(speaker.looping, isNull);
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('scales: pick a key and scale, play the box, tap a note', (tester) async {
    final speaker = SilentSpeaker();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ParchordApp(source: FakeMic(), speaker: speaker, now: DateTime(2026, 12, 11, 20)),
    );
    await tester.pump();
    final row = find.bySemanticsLabel(RegExp(r'^Scales\.'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('^A minor pentatonic. Notes A, C, D, E, G')),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel('E'));
    await tester.pump();
    await tester.ensureVisible(find.bySemanticsLabel('Blues'));
    await tester.tap(find.bySemanticsLabel('Blues'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^E blues. Notes E, G, A, B♭, B, D')), findsOneWidget);

    final play = find.bySemanticsLabel('Play the scale up and down');
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pump(const Duration(milliseconds: 400));
    expect(speaker.played, hasLength(1));
    expect(find.bySemanticsLabel('Playing the scale'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(seconds: 2));
    expect(find.bySemanticsLabel('Play the scale up and down'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Every tool'), findsOneWidget);
  });

  testWidgets('progressions: loop in time, change key, stop', (tester) async {
    final speaker = SilentSpeaker();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ParchordApp(source: FakeMic(), speaker: speaker, now: DateTime(2026, 12, 11, 20)),
    );
    await tester.pump();
    final row = find.bySemanticsLabel(RegExp(r'^Progressions\.'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('I, G major'), findsOneWidget);
    expect(find.bySemanticsLabel('vi, E minor'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('IV, C major'));
    await tester.pump();
    expect(speaker.played, hasLength(1));

    final play = find.bySemanticsLabel('Play the progression');
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pump(const Duration(milliseconds: 100));
    expect(speaker.looping, isNotNull);
    // Four beats at 96 bpm is 2.5 seconds: the second chord is lit.
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 1500));
    final card = tester.getSemantics(find.bySemanticsLabel('V, D major'));
    expect(card.flagsCollection.isSelected, ui.Tristate.isTrue);

    final d = find.bySemanticsLabel('D');
    await tester.ensureVisible(d);
    await tester.tap(d);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel('I, D major'), findsOneWidget);
    expect(speaker.looping, isNotNull, reason: 'it keeps playing in the new key');

    final stop = find.bySemanticsLabel('Stop the progression');
    await tester.ensureVisible(stop);
    await tester.tap(stop);
    await tester.pump();
    expect(speaker.looping, isNull);
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('practice: start and stop a session, change the goal, keep it on the phone', (
    tester,
  ) async {
    final store = MemoryStore();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ParchordApp(
        source: FakeMic(),
        speaker: SilentSpeaker(),
        store: store,
        now: DateTime(2026, 12, 11, 20),
      ),
    );
    await tester.pump();
    final row = find.bySemanticsLabel(RegExp(r'^Practice\.'));
    // Bring it to the middle, clear of the tab bar floating at the bottom.
    await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
    await tester.pump();
    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Start a session and Hum will keep count.'), findsOneWidget);
    expect(find.text('of 15 minutes today'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Start practising'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Stop practising'), findsOneWidget);
    expect(store.files[PracticeLog.fileName], contains('startedAt'));
    await tester.tap(find.bySemanticsLabel('Stop practising'));
    await tester.pump(const Duration(seconds: 3));
    expect(store.files[PracticeLog.fileName], isNot(contains('startedAt')));

    final longer = find.byTooltip('Longer goal');
    await tester.ensureVisible(longer);
    await tester.tap(longer);
    await tester.pump();
    expect(find.bySemanticsLabel('Goal 20 minutes'), findsOneWidget);
    expect(store.files[PracticeLog.fileName], contains('"goal":20'));
    await tester.pump(const Duration(milliseconds: 600));
  });

  Future<(MemoryStore, FakeMic, SilentSpeaker)> openTool(WidgetTester tester, String name) async {
    final store = MemoryStore();
    final mic = FakeMic();
    final speaker = SilentSpeaker();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ParchordApp(source: mic, speaker: speaker, store: store, now: DateTime(2026, 12, 11, 20)),
    );
    await tester.pump();
    final row = find.bySemanticsLabel(RegExp('^$name\\.'));
    await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
    await tester.pump();
    await tester.tap(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    return (store, mic, speaker);
  }

  Future<void> play(WidgetTester tester, FakeMic mic, int chunks) async {
    for (var i = 0; i < chunks; i++) {
      mic.controller.add(Float32List.fromList(List.filled(4410, i.isEven ? 0.3 : -0.3)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('recorder: record a take, play it, delete it and undo', (tester) async {
    final (store, mic, speaker) = await openTool(tester, 'Recorder');
    expect(
      find.text('Nothing yet. Record a riff, an idea or a whole song, and it lands here.'),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel('Start recording'));
    await tester.pump();
    await tester.pump();
    expect(mic.listens, 1);
    expect(find.bySemanticsLabel('Stop recording'), findsOneWidget);
    await play(tester, mic, 12);
    expect(find.bySemanticsLabel(RegExp(r'^Recording, 0:01')), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Stop recording'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Take 1'), findsOneWidget);
    expect(store.blobs.keys.single, endsWith('.wav'));
    expect(store.files['takes.json'], contains('Take 1'));

    final playTake = find.byTooltip('Play Take 1');
    await tester.ensureVisible(playTake);
    await tester.tap(playTake);
    await tester.pump();
    await tester.pump();
    expect(speaker.looping, isNotNull);
    expect(find.byTooltip('Stop Take 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Stop Take 1'));
    await tester.pump();
    expect(speaker.looping, isNull);

    await tester.tap(find.byTooltip('Delete Take 1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Take 1 deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Take 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(store.blobs, isNotEmpty, reason: 'an undone delete keeps the file');
  });

  testWidgets('looper: stomp to record, loop, add a layer and clear', (tester) async {
    final (_, mic, speaker) = await openTool(tester, 'Looper');
    expect(find.text('Stomp to record'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Start recording'));
    await tester.pump();
    await tester.pump();
    expect(mic.listens, 1);
    await play(tester, mic, 10);
    expect(find.textContaining('Recording 1.0'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close the loop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Looping 1.0 s, 1 layer'), findsOneWidget);
    expect(speaker.looping, isNotNull);

    await tester.tap(find.bySemanticsLabel('Record a layer'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Adding a layer'), findsOneWidget);
    await play(tester, mic, 11);
    expect(find.text('Looping 1.0 s, 2 layers'), findsOneWidget);

    final timing = find.byTooltip('More correction');
    await tester.ensureVisible(timing);
    await tester.tap(timing);
    await tester.pump();
    expect(find.bySemanticsLabel('Layer timing 160 milliseconds'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Stomp to record'), findsOneWidget);
    expect(speaker.looping, isNull);
    await tester.pump(const Duration(milliseconds: 600));
  });
}
