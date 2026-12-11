import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parchord/app.dart';
import 'package:parchord/audio/mic.dart';
import 'package:parchord/theme/parchord_theme.dart';

import 'fake_mic.dart';
import 'signals.dart';

void main() {
  setUpAll(() => PcFonts.useGoogleFonts = false);

  Future<void> pumpApp(WidgetTester tester, FakeMic mic) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ParchordApp(source: mic, now: DateTime(2026, 12, 11, 20)));
    await tester.pump();
  }

  testWidgets('home shows the greeting and the tools', (tester) async {
    final mic = FakeMic();
    await pumpApp(tester, mic);
    expect(find.text('Good evening. Hum is warmed up.'), findsOneWidget);
    expect(find.text('Tuner'), findsOneWidget);
    expect(find.text('Splitter'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('Soon'), findsNWidgets(3));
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
}
