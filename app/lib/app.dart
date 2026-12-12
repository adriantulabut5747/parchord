import 'package:material_ui/material_ui.dart';

import 'audio/mic.dart';
import 'audio/mic_factory.dart';
import 'audio/speaker.dart';
import 'audio/speaker_factory.dart';
import 'chords/chord_library.dart';
import 'metronome/metronome.dart';
import 'screens/chords_screen.dart';
import 'screens/home_screen.dart';
import 'screens/metronome_screen.dart';
import 'practice/practice_log.dart';
import 'screens/practice_screen.dart';
import 'screens/progressions_screen.dart';
import 'screens/scales_screen.dart';
import 'screens/splitter_screen.dart';
import 'splitter/splitter_controller.dart';
import 'splitter/splitter_engine.dart';
import 'splitter/splitter_factory.dart';
import 'screens/tuner_screen.dart';
import 'recorder/looper.dart';
import 'recorder/recorder.dart';
import 'screens/looper_screen.dart';
import 'screens/recorder_screen.dart';
import 'storage/store.dart';
import 'theme/parchord_theme.dart';
import 'tuner/tuner_controller.dart';
import 'widgets/chrome.dart';
import 'widgets/grain.dart';
import 'widgets/scene.dart';

const appVersion = '1.0.0';

class ParchordApp extends StatelessWidget {
  const ParchordApp({
    super.key,
    this.source,
    this.speaker,
    this.store,
    this.now,
    this.splitter,
    this.splitterAppOnly = false,
  });

  /// The microphone; tests pass a fake.
  final SampleSource? source;

  /// The speaker; tests pass a silent one.
  final Speaker? speaker;

  /// Where the practice log is kept; tests pass one in memory.
  final Store? store;
  final DateTime? now;

  /// The splitter; tests pass a fake. Null means the platform's own, which
  /// the web preview doesn't have.
  final SplitterEngine? splitter;

  /// Shows the web preview's splitter note even where a splitter exists, for
  /// tests and screenshots.
  final bool splitterAppOnly;

  @override
  Widget build(BuildContext context) {
    final engine = splitterAppOnly ? null : (splitter ?? createSplitter());
    return MaterialApp(
      title: 'parchord',
      debugShowCheckedModeBanner: false,
      theme: parchordTheme(),
      home: Shell(
        source: source ?? createMic(),
        speaker: speaker ?? createSpeaker(),
        store: store ?? createStore(),
        splitter: engine,
        now: now,
      ),
    );
  }
}

/// The four tabs and the floating pill bar.
class Shell extends StatefulWidget {
  const Shell({
    super.key,
    required this.source,
    required this.speaker,
    required this.store,
    this.splitter,
    this.now,
  });

  final SampleSource source;
  final Speaker speaker;
  final Store store;

  /// Null on the web preview.
  final SplitterEngine? splitter;
  final DateTime? now;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  static const _tabs = ['Home', 'Tune', 'Chords', 'Tempo'];
  static const _tune = 1;

  late final TunerController _tuner = TunerController(source: widget.source);
  final _chords = ChordLibrary();
  late final Metronome _metronome = Metronome(speaker: widget.speaker);
  late final PracticeLog _practice = PracticeLog(
    store: widget.store,
    clock: widget.now == null ? null : () => widget.now!,
  );
  late final RecorderController _recorder = RecorderController(
    source: widget.source,
    speaker: widget.speaker,
    store: widget.store,
    clock: widget.now == null ? null : () => widget.now!,
  );
  late final Looper _looper = Looper(source: widget.source, speaker: widget.speaker);
  // Made the first time the splitter opens, then kept, so a split carries on
  // while you use the rest of the app.
  SplitterController? _splitter;
  int _tab = 0;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _practice.load();
    _recorder.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tuner.dispose();
    _chords.dispose();
    _metronome.dispose();
    _practice.dispose();
    _recorder.dispose();
    _looper.dispose();
    _splitter?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    // The phone stops the loop when the app goes to the background.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _metronome.stop();
    _syncMic();
  }

  /// The microphone runs only while the tuner is on screen.
  void _syncMic() {
    if (_tab == _tune && _foreground) {
      _tuner.start();
    } else {
      _tuner.stop();
    }
  }

  void _select(int i) {
    if (i == _tab) return;
    setState(() => _tab = i);
    _syncMic();
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_tab) {
      0 => HomeScreen(
        onTuneUp: () => _select(_tune),
        onChords: () => _select(2),
        onMetronome: () => _select(3),
        onScales: () =>
            Navigator.of(context)
                .push(ToolPage.route('Scales', ScalesScreen(speaker: widget.speaker))),
        onProgressions: () => Navigator.of(context).push(
          ToolPage.route(
            'Progressions',
            ProgressionsScreen(speaker: widget.speaker, metronome: _metronome),
          ),
        ),
        onPractice: () =>
            Navigator.of(context).push(ToolPage.route('Practice', PracticeScreen(log: _practice))),
        onRecorder: () {
          // One sound at a time: the metronome and a take share the speaker.
          _metronome.stop();
          Navigator.of(context)
              .push(ToolPage.route('Recorder', RecorderScreen(controller: _recorder)));
        },
        onLooper: () {
          _metronome.stop();
          Navigator.of(context).push(ToolPage.route('Looper', LooperScreen(looper: _looper)));
        },
        onSplitter: () {
          _metronome.stop();
          final engine = widget.splitter;
          if (engine != null && _splitter == null) {
            _splitter = SplitterController(engine: engine)..init();
          }
          Navigator.of(context)
              .push(ToolPage.route('Splitter', SplitterScreen(controller: _splitter)));
        },
        splitterAppOnly: widget.splitter == null,
        now: widget.now,
      ),
      1 => TunerScreen(controller: _tuner),
      2 => ChordsScreen(library: _chords, speaker: widget.speaker),
      _ => MetronomeScreen(metronome: _metronome),
    };

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: Scaffold(
        body: Stack(
          children: [
            // Blue glow: under the meter on the tuner, behind the hero on home.
            AnimatedPositioned(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              left: -80,
              right: -80,
              top: _tab == _tune ? null : -160,
              bottom: _tab == _tune ? -120 : null,
              height: _tab == _tune ? 520 : 420,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: BlueGlow(
                  key: ValueKey(_tab == _tune),
                  fromBottom: _tab == _tune,
                  strength: _tab == _tune ? 0.42 : 0.16,
                ),
              ),
            ),
            // The night scene sits low behind the tuner, its strings
            // shimmering while a string rings and glowing when it's in tune.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 160,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _tab == _tune ? 0.8 : 0,
                  duration: const Duration(milliseconds: 400),
                  child: TickerMode(
                    enabled: _tab == _tune,
                    child: ListenableBuilder(
                      listenable: _tuner,
                      builder: (context, _) => NightScene(
                        full: false,
                        energy: _tuner.isHearing ? 1 : 0,
                        glow: _tuner.mood == HumMood.inTune ? 1 : 0,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  AppHeader(onSettings: () => _showSettings(context), onLogo: () => _select(0)),
                  Expanded(child: body),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: PillNav(labels: _tabs, selected: _tab, onSelected: _select),
                  ),
                ],
              ),
            ),
            const Positioned.fill(child: Grain()),
          ],
        ),
      ),
    );
  }

  void _showSettings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([_tuner, _chords]),
        builder: (context, _) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Settings', style: PcFonts.display(34)),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(child: Text('Reference pitch', style: PcFonts.style(size: 17))),
                      Text(
                        'A4 = ${_tuner.a4.round()} Hz',
                        style: PcFonts.style(size: 17, color: Pc.accent),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Most music uses 440 Hz. Change it to match a piano or a recording.',
                    style: PcFonts.style(size: 14, color: Pc.muted),
                  ),
                  Slider(
                    value: _tuner.a4,
                    min: 430,
                    max: 450,
                    divisions: 20,
                    label: '${_tuner.a4.round()} Hz',
                    semanticFormatterCallback: (v) => 'A4 ${v.round()} hertz',
                    onChanged: _tuner.setA4,
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _tuner.a4 == 440 ? null : () => _tuner.setA4(440),
                      child: Text(
                        'Reset to 440 Hz',
                        style: PcFonts.style(
                          size: 15,
                          color: _tuner.a4 == 440 ? Pc.muted : Pc.accent,
                        ),
                      ),
                    ),
                  ),
                  const Divider(color: Pc.border, height: 32),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Left-handed chord shapes', style: PcFonts.style(size: 17)),
                    subtitle: Text(
                      'Mirror the chord diagrams, low E on the right.',
                      style: PcFonts.style(size: 14, color: Pc.muted),
                    ),
                    value: _chords.lefty,
                    onChanged: _chords.setLefty,
                  ),
                  const Divider(color: Pc.border, height: 32),
                  Text(
                    'parchord $appVersion. Everything works offline, and sound from the microphone stays on your phone.',
                    style: PcFonts.style(size: 14, color: Pc.muted, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
