import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/speaker.dart';
import '../audio/synth.dart';
import '../chords/chord_theory.dart';
import '../chords/voicings.dart';
import '../metronome/metronome.dart';
import '../theme/parchord_theme.dart';
import '../theory/scales.dart';
import '../widgets/chord_diagram.dart';
import '../widgets/pickers.dart';
import '../widgets/play_button.dart';

/// Progressions: the chord changes behind thousands of songs, in any key,
/// strummed round and round in time so you can play along.
class ProgressionsScreen extends StatefulWidget {
  const ProgressionsScreen({super.key, required this.speaker, this.metronome});

  final Speaker speaker;

  /// The app's metronome: its tempo is the starting tempo here, and it
  /// stops when a progression starts, since both use the speaker's loop.
  final Metronome? metronome;

  @override
  State<ProgressionsScreen> createState() => _ProgressionsScreenState();
}

class _ProgressionsScreenState extends State<ProgressionsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Synth _synth = Synth(sampleRate: widget.speaker.sampleRate);
  late final Ticker _ticker = createTicker(_tick);
  final _beat = ValueNotifier<double>(0);

  int _keyIndex = 7; // G: friendly open chords for most progressions.
  Progression _progression = Progressions.all.first;
  int _current = 0;
  late int _bpm = (widget.metronome?.bpm ?? 90).clamp(50, 160);
  bool _playing = false;
  int _loopToken = 0;
  Duration? _startedAt;

  static const beatsPerChord = 4;

  Root get _key => roots[_keyIndex];
  List<Chord> get _chords => _progression.inKey(_key);

  /// The open shape when there is one, so the changes are easy to play.
  Voicing _voicing(Chord c) => voicingsFor(c).first;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _stop();
  }

  void _tick(Duration elapsed) {
    final start = _startedAt;
    if (start == null) {
      _startedAt = elapsed;
      return;
    }
    final beats = (elapsed - start).inMicroseconds / 1e6 * _bpm / 60;
    final total = _chords.length * beatsPerChord;
    final at = beats % total;
    final chord = (at / beatsPerChord).floor();
    _beat.value = at - chord * beatsPerChord;
    if (chord != _current) {
      setState(() => _current = chord);
      if (chord == 0) HapticFeedback.lightImpact();
    }
  }

  Future<void> _start() async {
    widget.metronome?.stop();
    final token = ++_loopToken;
    final sound = _synth.progression(
      [for (final c in _chords) _voicing(c).midi],
      bpm: _bpm.toDouble(),
      beatsPerChord: beatsPerChord,
      loop: true,
    );
    setState(() {
      _playing = true;
      _current = 0;
    });
    _beat.value = 0;
    try {
      await widget.speaker.loop(sound);
    } catch (_) {}
    if (!mounted || token != _loopToken) return;
    // Count from when the speaker has the loop, so the lit chord is the one
    // you hear.
    _startedAt = null;
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
  }

  void _stop() {
    if (!_playing) return;
    _loopToken++;
    widget.speaker.stopLoop().catchError((_) {});
    _ticker.stop();
    _beat.value = 0;
    if (mounted) setState(() => _playing = false);
  }

  void _toggle() {
    HapticFeedback.lightImpact();
    _playing ? _stop() : _start();
  }

  /// Changes something the loop is made from, and starts it again if it
  /// was playing.
  void _change(VoidCallback fn) {
    final was = _playing;
    if (was) _stop();
    setState(fn);
    if (was) _start();
  }

  void _strum(int i) {
    if (_playing) return;
    setState(() => _current = i);
    widget.speaker.play(_synth.strum(_voicing(_chords[i]).midi)).catchError((_) {});
    HapticFeedback.selectionClick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_playing) widget.speaker.stopLoop().catchError((_) {});
    _ticker.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chords = _chords;
    final current = math.min(_current, chords.length - 1);
    final chord = chords[current];
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final pad = EdgeInsets.symmetric(horizontal: wide ? 40 : 20);
        final diagramWidth = wide ? 260.0 : (c.maxWidth * 0.5).clamp(170.0, 220.0);
        final diagram = Semantics(
          button: true,
          label: '${chord.spokenName}, ${_progression.steps[current].numeral}',
          hint: _playing ? null : 'Tap to strum',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => _strum(current),
            child: SizedBox(
              width: diagramWidth,
              child: ChordDiagram(chord: chord, voicing: _voicing(chord)),
            ),
          ),
        );
        final cards = _ChordCards(
          chords: chords,
          steps: _progression.steps,
          current: current,
          playing: _playing,
          beat: _beat,
          onTap: _strum,
        );
        final transport = Row(
          children: [
            _TempoStepper(bpm: _bpm, onChanged: (v) => _change(() => _bpm = v)),
            const Spacer(),
            GlassPlayButton(
              size: 72,
              playing: _playing,
              onTap: _toggle,
              playLabel: 'Play the progression',
              stopLabel: 'Stop the progression',
            ),
          ],
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.only(top: 4, bottom: 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: pad,
                    child: _ProgressionTitle(progression: _progression, keyRoot: _key),
                  ),
                  const SizedBox(height: 16),
                  if (wide)
                    Padding(
                      padding: pad,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          diagram,
                          const SizedBox(width: 40),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [cards, const SizedBox(height: 24), transport],
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Padding(padding: pad, child: cards),
                    const SizedBox(height: 14),
                    Center(child: diagram),
                    const SizedBox(height: 10),
                    Padding(padding: pad, child: transport),
                  ],
                  const SizedBox(height: 20),
                  ScrollRow(
                    selected: _keyIndex,
                    itemExtent: 52,
                    children: [
                      for (var i = 0; i < roots.length; i++)
                        RootKey(
                          root: roots[i],
                          selected: i == _keyIndex,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _change(() => _keyIndex = i);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ScrollRow(
                    selected: Progressions.all.indexOf(_progression),
                    itemExtent: null,
                    children: [
                      for (final p in Progressions.all)
                        LabelPill(
                          label: p.name,
                          selected: p == _progression,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _change(() {
                              _progression = p;
                              _current = 0;
                            });
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The name, the key, the numerals and a line on where you've heard it.
class _ProgressionTitle extends StatelessWidget {
  const _ProgressionTitle({required this.progression, required this.keyRoot});

  final Progression progression;
  final Root keyRoot;

  @override
  Widget build(BuildContext context) {
    final key = '${keyRoot.name} ${progression.minor ? 'minor' : 'major'}';
    return Semantics(
      liveRegion: true,
      label: '${progression.name} in $key. ${progression.blurb}',
      excludeSemantics: true,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        layoutBuilder: (current, previous) =>
            Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(a),
            child: child,
          ),
        ),
        child: Column(
          key: ValueKey('${progression.id} $key'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: progression.name, style: PcFonts.display(44)),
                  TextSpan(
                    text: '  in $key',
                    style: PcFonts.style(size: 18, color: Pc.accent, letterSpacingEm: -0.02),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(progression.blurb, style: PcFonts.style(size: 15, color: Pc.muted, height: 1.35)),
          ],
        ),
      ),
    );
  }
}

/// One card per bar: the Roman numeral over the chord. The one playing is
/// lit and fills up beat by beat.
class _ChordCards extends StatelessWidget {
  const _ChordCards({
    required this.chords,
    required this.steps,
    required this.current,
    required this.playing,
    required this.beat,
    required this.onTap,
  });

  final List<Chord> chords;
  final List<ProgressionStep> steps;
  final int current;
  final bool playing;
  final ValueNotifier<double> beat;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // Four to a row, like bars on a chart.
        const gap = 8.0;
        final w = (c.maxWidth - gap * 3) / 4;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < chords.length; i++)
              _ChordCard(
                width: w,
                chord: chords[i],
                numeral: steps[i].numeral,
                lit: i == current,
                beat: playing && i == current ? beat : null,
                onTap: () => onTap(i),
              ),
          ],
        );
      },
    );
  }
}

class _ChordCard extends StatelessWidget {
  const _ChordCard({
    required this.width,
    required this.chord,
    required this.numeral,
    required this.lit,
    required this.beat,
    required this.onTap,
  });

  final double width;
  final Chord chord;
  final String numeral;
  final bool lit;
  final ValueNotifier<double>? beat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: lit,
      label: '$numeral, ${chord.spokenName}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          width: width,
          height: 76,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: lit ? const Color(0x1FC3CAFF) : Pc.surface,
            border: Border.all(color: lit ? Pc.accent.withValues(alpha: 0.7) : Pc.border),
            boxShadow: lit
                ? const [BoxShadow(color: Color(0x553446F0), blurRadius: 20, offset: Offset(0, 6))]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      numeral,
                      style: PcFonts.style(
                        size: 12,
                        weight: FontWeight.w500,
                        letterSpacingEm: 0.04,
                        color: lit ? Pc.accent : Pc.muted,
                      ),
                    ),
                    const Spacer(),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        chord.symbol,
                        style: PcFonts.style(
                          size: 22,
                          weight: FontWeight.w500,
                          letterSpacingEm: -0.04,
                          color: lit ? Pc.text : Pc.text.withValues(alpha: 0.86),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Four beat ticks along the bottom, filling as the bar plays.
              if (beat != null)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 6,
                  height: 3,
                  child: ValueListenableBuilder<double>(
                    valueListenable: beat!,
                    builder: (context, b, _) => Row(
                      children: [
                        for (var k = 0; k < 4; k++) ...[
                          if (k > 0) const SizedBox(width: 3),
                          Expanded(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                color: b >= k ? Pc.accent : const Color(0x33C3CAFF),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TempoStepper extends StatelessWidget {
  const _TempoStepper({required this.bpm, required this.onChanged});

  final int bpm;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget side(String tooltip, String glyph, int delta) => Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: InkResponse(
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged((bpm + delta).clamp(50, 160));
          },
          radius: 24,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Text(glyph, style: PcFonts.style(size: 20, color: Pc.text)),
            ),
          ),
        ),
      ),
    );
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Pc.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Pc.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          side('Slower', '−', -5),
          Semantics(
            label: 'Tempo $bpm beats a minute',
            excludeSemantics: true,
            child: SizedBox(
              width: 74,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('$bpm', style: PcFonts.style(size: 17, weight: FontWeight.w500, height: 1)),
                  const SizedBox(height: 2),
                  Text('bpm', style: PcFonts.style(size: 11, color: Pc.muted, height: 1)),
                ],
              ),
            ),
          ),
          side('Faster', '+', 5),
        ],
      ),
    );
  }
}
