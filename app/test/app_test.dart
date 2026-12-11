import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parchord/app.dart';
import 'package:parchord/audio/mic.dart';
import 'package:parchord/audio/speaker.dart';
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

  testWidgets('home shows the greeting and the tools', (tester) async {
    final mic = FakeMic();
    await pumpApp(tester, mic);
    expect(find.text('Good evening. Hum is warmed up.'), findsOneWidget);
    expect(find.text('Tuner'), findsOneWidget);
    expect(find.text('Splitter'), findsOneWidget);
    expect(find.text('Chords'), findsWidgets);
    expect(find.text('Ready'), findsNWidgets(3));
    expect(find.text('Soon'), findsNWidgets(2));
    expect(mic.listens, 0, reason: 'the microphone stays off on home');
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
    await tester.tap(find.bySemanticsLabel('Home'));
    await tester.pump();
    expect(mic.controller.hasListener, isFalse);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('asks for the microphone on the tuner', (tester) async {
    final mic = FakeMic(initial: MicPermission.notGranted);
    await pumpApp(tester, mic);
    await tester.tap(find.bySemanticsLabel('Tune'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Microphone is off'), findsOneWidget);
    await tester.ensureVisible(find.text('Allow microphone'));
    await tester.tap(find.text('Allow microphone'));
    await tester.pump();
    await tester.pump();
    expect(mic.listens, 1);
    expect(find.text('Pluck a string'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Home'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('tuning sheet switches to drop D', (tester) async {
    final mic = FakeMic();
    await pumpApp(tester, mic);
    await tester.tap(find.bySemanticsLabel('Tune'));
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
    await tester.tap(find.bySemanticsLabel('Home'));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('settings change the reference pitch', (tester) async {
    await pumpApp(tester, FakeMic());
    await tester.tap(find.byTooltip('Settings'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('A4 = 440 Hz'), findsOneWidget);
    expect(find.text('Reset to 440 Hz'), findsOneWidget);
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
    await tester.tap(find.bySemanticsLabel('Chords').last);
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
    await tester.tap(find.bySemanticsLabel('Tempo').last);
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
}
