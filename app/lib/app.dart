import 'package:material_ui/material_ui.dart';

import 'audio/mic.dart';
import 'audio/mic_factory.dart';
import 'audio/speaker.dart';
import 'audio/speaker_factory.dart';
import 'chords/chord_library.dart';
import 'menu/menu_prefs.dart';
import 'menu/tools.dart';
import 'metronome/metronome.dart';
import 'screens/chords_screen.dart';
import 'screens/menu_screen.dart';
import 'screens/soon_screen.dart';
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
import 'pitch/notes.dart';
import 'storage/app_settings.dart';
import 'storage/store.dart';
import 'theme/parchord_theme.dart';
import 'tuner/tuner_controller.dart';
import 'widgets/chrome.dart';
import 'widgets/grain.dart';
import 'widgets/nav.dart';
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

/// The bottom bar's five places, with the Menu in the middle, and the
/// hamburger's settings.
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
  late final MenuPrefs _menu = MenuPrefs(store: widget.store);
  late final AppSettings _settings = AppSettings(
    store: widget.store,
    tuner: _tuner,
    chords: _chords,
  );
  // Made the first time the splitter opens, then kept, so a split carries on
  // while you use the rest of the app.
  SplitterController? _splitter;

  // The app opens on the Menu.
  NavTab _tab = NavTab.menu;

  /// The tool showing in the Tools tab.
  ToolId _tool = ToolId.tuner;
  bool _foreground = true;

  bool get _onTuner => _tab == NavTab.tools && _tool == ToolId.tuner;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _practice.load();
    _recorder.load();
    _menu.load();
    _settings.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.dispose();
    _tuner.dispose();
    _chords.dispose();
    _metronome.dispose();
    _practice.dispose();
    _recorder.dispose();
    _looper.dispose();
    _menu.dispose();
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
    if (_onTuner && _foreground) {
      _tuner.start();
    } else {
      _tuner.stop();
    }
  }

  /// One sound at a time: the metronome stops for tools that record or play.
  void _quietFor(ToolId tool) {
    if (tool == ToolId.recorder || tool == ToolId.looper || tool == ToolId.splitter) {
      _metronome.stop();
    }
  }

  void _select(NavTab tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    switch (tab) {
      case NavTab.tools:
        _quietFor(_tool);
        _menu.opened(_tool);
      case NavTab.splitter:
        final engine = widget.splitter;
        if (engine != null && _splitter == null) {
          _splitter = SplitterController(engine: engine)..init();
        }
        _quietFor(ToolId.splitter);
        _menu.opened(ToolId.splitter);
      case NavTab.menu || NavTab.simulator || NavTab.player:
        break;
    }
    _syncMic();
  }

  void _showTool(ToolId tool) {
    if (_tab == NavTab.tools && _tool == tool) return;
    setState(() => _tool = tool);
    if (_tab == NavTab.tools) {
      _quietFor(tool);
      _menu.opened(tool);
      _syncMic();
    } else {
      _select(NavTab.tools);
    }
  }

  /// Opens a tool from the Menu, wherever it lives.
  void _open(ToolId tool) {
    switch (tool) {
      case ToolId.practice:
        _menu.opened(tool);
        Navigator.of(context).push(ToolPage.route('Practice', PracticeScreen(log: _practice)));
      case ToolId.splitter:
        _select(NavTab.splitter);
      case ToolId.simulator:
        _select(NavTab.simulator);
      case ToolId.player:
        _select(NavTab.player);
      default:
        _showTool(tool);
    }
  }

  Widget _toolBody(ToolId tool) => switch (tool) {
    ToolId.tuner => TunerScreen(controller: _tuner),
    ToolId.chords => ChordsScreen(library: _chords, speaker: widget.speaker),
    ToolId.metronome => MetronomeScreen(metronome: _metronome),
    ToolId.scales => ScalesScreen(speaker: widget.speaker),
    ToolId.progressions => ProgressionsScreen(speaker: widget.speaker, metronome: _metronome),
    ToolId.recorder => RecorderScreen(controller: _recorder),
    ToolId.looper => LooperScreen(looper: _looper),
    _ => const SizedBox.shrink(),
  };

  @override
  Widget build(BuildContext context) {
    const tools = ToolId.inToolsTab;
    final body = switch (_tab) {
      NavTab.menu => MenuScreen(
        prefs: _menu,
        practice: _practice,
        onOpen: _open,
        splitterAppOnly: widget.splitter == null,
        now: widget.now,
      ),
      NavTab.tools => KeyedSubtree(key: ValueKey(_tool), child: _toolBody(_tool)),
      NavTab.splitter => SplitterScreen(controller: _splitter),
      NavTab.simulator => const SoonScreen(tool: ToolId.simulator),
      NavTab.player => const SoonScreen(tool: ToolId.player),
    };

    return PopScope(
      canPop: _tab == NavTab.menu,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(NavTab.menu);
      },
      child: Scaffold(
        body: Stack(
          children: [
            // Blue glow: under the meter on the tuner, behind the hero
            // everywhere else.
            AnimatedPositioned(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              left: -80,
              right: -80,
              top: _onTuner ? null : -160,
              bottom: _onTuner ? -120 : null,
              height: _onTuner ? 520 : 420,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: BlueGlow(
                  key: ValueKey(_onTuner),
                  fromBottom: _onTuner,
                  strength: _onTuner ? 0.42 : 0.16,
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
                  opacity: _onTuner ? 0.8 : 0,
                  duration: const Duration(milliseconds: 400),
                  child: TickerMode(
                    enabled: _onTuner,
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
                  AppHeader(
                    onSettings: () => _showSettings(context),
                    onLogo: () => _select(NavTab.menu),
                    middle: _tab == NavTab.tools
                        ? ToolSwitcher(
                            labels: [for (final t in tools) t.title],
                            selected: tools.indexOf(_tool),
                            onSelected: (i) => _showTool(tools[i]),
                          )
                        : null,
                  ),
                  Expanded(child: body),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: MenuNav(selected: _tab, onSelected: _select),
                      ),
                    ),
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

  /// The hamburger: settings and about, nothing that the Menu already has.
  void _showSettings(BuildContext context) {
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 12),
      child: Semantics(
        header: true,
        child: Text(text, style: PcFonts.style(size: 13, color: Pc.muted, letterSpacingEm: 0.02)),
      ),
    );
    Widget note(String text) =>
        Text(text, style: PcFonts.style(size: 14, color: Pc.muted, height: 1.4));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => ListenableBuilder(
        listenable: Listenable.merge([_tuner, _chords, _practice]),
        builder: (context, _) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Settings', style: PcFonts.display(34)),
                  heading('Tuner'),
                  Text('Tuning', style: PcFonts.style(size: 17)),
                  const SizedBox(height: 4),
                  note(
                    'The tuner opens on this one. You can still pick another on the tuner itself.',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final t in Tunings.all)
                        _Choice(
                          label: t.name,
                          selected: !_tuner.chromatic && _tuner.tuning.id == t.id,
                          onTap: () => _tuner.setTuning(t),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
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
                  note('Most music uses 440 Hz. Change it to match a piano or a recording.'),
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
                  heading('Chords'),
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
                  heading('Practice'),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Daily goal', style: PcFonts.style(size: 17)),
                            const SizedBox(height: 4),
                            note('Hum counts your streak on days you play five minutes.'),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleIconButton(
                        tooltip: 'Shorter daily goal',
                        onPressed: () => _practice.setGoal(_practice.goalMinutes - 5),
                        child: Text('−', style: PcFonts.style(size: 18)),
                      ),
                      Semantics(
                        label: 'Daily goal ${_practice.goalMinutes} minutes',
                        excludeSemantics: true,
                        child: SizedBox(
                          width: 64,
                          child: Text(
                            '${_practice.goalMinutes} min',
                            textAlign: TextAlign.center,
                            style: PcFonts.style(size: 17, color: Pc.accent),
                          ),
                        ),
                      ),
                      CircleIconButton(
                        tooltip: 'Longer daily goal',
                        onPressed: () => _practice.setGoal(_practice.goalMinutes + 5),
                        child: Text('+', style: PcFonts.style(size: 18)),
                      ),
                    ],
                  ),
                  heading('Privacy'),
                  note(
                    'The microphone is on only while the tuner is open or you are recording. '
                    'Sound is analysed on your phone and never sent anywhere. Your practice log, '
                    'takes and splits stay on this phone. The only download is the splitter’s '
                    'model, once.',
                  ),
                  heading('About'),
                  note('parchord $appVersion. Everything else works offline.'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small pill to pick one of a few options, like a tuning.
class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? Pc.text : Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: selected ? Pc.text : Pc.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              label,
              style: PcFonts.style(
                size: 14,
                weight: selected ? FontWeight.w500 : FontWeight.w400,
                color: selected ? Pc.onAccent : Pc.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
