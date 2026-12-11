import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/speaker.dart';
import '../audio/synth.dart';
import '../chords/chord_theory.dart';
import '../theme/parchord_theme.dart';
import '../theory/scales.dart';
import '../widgets/pickers.dart';
import '../widgets/play_button.dart';
import '../widgets/scale_neck.dart';

/// Scales: pick a key and a scale, see every note of it on the neck, and
/// hear the box played up and back down.
class ScalesScreen extends StatefulWidget {
  const ScalesScreen({super.key, required this.speaker});

  final Speaker speaker;

  @override
  State<ScalesScreen> createState() => _ScalesScreenState();
}

class _ScalesScreenState extends State<ScalesScreen> with SingleTickerProviderStateMixin {
  late final Synth _synth = Synth(sampleRate: widget.speaker.sampleRate);
  final _flash = ValueNotifier<NeckFlash>((spot: null, glow: 0));
  late final Ticker _ticker = createTicker(_tick);

  int _rootIndex = 9; // A: the key most people learn their first scale in.
  Scale _scale = Scales.minorPentatonic;
  bool _degrees = false;

  /// What is playing: a run up and down the box, or one tapped note.
  List<NeckSpot> _run = const [];
  bool _running = false;
  Duration _startedAt = Duration.zero;
  static const _gap = 0.3;

  Root get _root => roots[_rootIndex];

  void _tick(Duration elapsed) {
    final t = (elapsed - _startedAt).inMicroseconds / 1e6;
    final i = (t / _gap).floor();
    if (i >= _run.length) {
      final fade = t - (_run.length - 1) * _gap;
      if (fade > 1.6) {
        _ticker.stop();
        _flash.value = (spot: null, glow: 0);
        if (_running) setState(() => _running = false);
        return;
      }
      _flash.value = (spot: _run.last, glow: math.exp(-fade * 2.2));
      if (_running) setState(() => _running = false);
      return;
    }
    _flash.value = (spot: _run[i], glow: math.exp(-(t - i * _gap) * 4));
  }

  void _start(List<NeckSpot> run) {
    _run = run;
    if (_ticker.isActive) _ticker.stop();
    _startedAt = Duration.zero;
    _ticker.start();
  }

  void _play() {
    if (_running) return;
    final up = scaleBox(_scale, _root);
    final run = [...up, ...up.reversed.skip(1)];
    widget.speaker.play(_synth.melody([for (final s in run) s.midi], gap: _gap)).catchError((_) {});
    HapticFeedback.lightImpact();
    setState(() => _running = true);
    _start(run);
  }

  void _pluck(NeckSpot spot) {
    widget.speaker.play(_synth.pluck(spot.midi)).catchError((_) {});
    HapticFeedback.selectionClick();
    if (_running) return;
    _start([spot]);
  }

  void _select({int? root, Scale? scale}) {
    HapticFeedback.selectionClick();
    setState(() {
      if (root != null) _rootIndex = root;
      if (scale != null) _scale = scale;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final pad = EdgeInsets.symmetric(horizontal: wide ? 40 : 20);
        return SingleChildScrollView(
          padding: const EdgeInsets.only(top: 4, bottom: 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: pad,
                    child: _ScaleTitle(root: _root, scale: _scale, degrees: _degrees),
                  ),
                  const SizedBox(height: 18),
                  ScaleNeck(
                    scale: _scale,
                    root: _root,
                    degrees: _degrees,
                    flash: _flash,
                    onTapSpot: _pluck,
                  ),
                  Padding(
                    padding: pad,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'The lit box is one hand position. Tap any dot to hear it.',
                            style: PcFonts.style(size: 13, color: Pc.muted, height: 1.35),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Segmented(
                          labels: const ['Notes', 'Degrees'],
                          selected: _degrees ? 1 : 0,
                          onSelected: (i) => setState(() => _degrees = i == 1),
                          semanticsFor: (l) => 'Show ${l.toLowerCase()} on the dots',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  ScrollRow(
                    selected: _rootIndex,
                    itemExtent: 52,
                    children: [
                      for (var i = 0; i < roots.length; i++)
                        RootKey(
                          root: roots[i],
                          selected: i == _rootIndex,
                          onTap: () => _select(root: i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ScrollRow(
                    selected: Scales.all.indexOf(_scale),
                    itemExtent: null,
                    children: [
                      for (final s in Scales.all)
                        LabelPill(
                          label: s.name,
                          selected: s == _scale,
                          onTap: () => _select(scale: s),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Padding(
                    padding: pad,
                    child: Row(
                      children: [
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            layoutBuilder: (current, previous) => Stack(
                              alignment: Alignment.centerLeft,
                              children: [...previous, ?current],
                            ),
                            child: Text(
                              _scale.blurb,
                              key: ValueKey(_scale.id),
                              style: PcFonts.style(size: 15, color: Pc.text, height: 1.35),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        GlassPlayButton(
                          size: 68,
                          playing: _running,
                          onTap: _play,
                          playLabel: 'Play the scale up and down',
                          stopLabel: 'Playing the scale',
                        ),
                      ],
                    ),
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

/// "A minor pentatonic", then the notes in a row like piano keys, each
/// with its step of the scale under it.
class _ScaleTitle extends StatelessWidget {
  const _ScaleTitle({required this.root, required this.scale, required this.degrees});

  final Root root;
  final Scale scale;
  final bool degrees;

  @override
  Widget build(BuildContext context) {
    final notes = scale.notesFrom(root);
    return Semantics(
      liveRegion: true,
      label: '${root.name} ${scale.name.toLowerCase()}. Notes ${notes.join(', ')}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            layoutBuilder: (current, previous) =>
                Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(a),
                child: child,
              ),
            ),
            child: Text.rich(
              key: ValueKey('${root.name} ${scale.id}'),
              TextSpan(
                children: [
                  TextSpan(text: root.name, style: PcFonts.display(56)),
                  TextSpan(
                    text: '\u2009 ${scale.name.toLowerCase()}',
                    style: PcFonts.display(40, color: Pc.accent),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (k, i) in scale.intervals.indexed)
                _NoteTile(note: notes[k], degree: i.label, root: k == 0, degrees: degrees),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({
    required this.note,
    required this.degree,
    required this.root,
    required this.degrees,
  });

  final String note;
  final String degree;
  final bool root;
  final bool degrees;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: 44,
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: root ? const Color(0xFFE9E4D6) : Pc.surface,
        border: Border.all(color: root ? const Color(0xFFE9E4D6) : Pc.border),
      ),
      child: Column(
        children: [
          Text(
            degrees ? degree : note,
            style: PcFonts.style(
              size: 16,
              weight: FontWeight.w500,
              letterSpacingEm: -0.02,
              color: root ? Pc.onAccent : Pc.text,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            degrees ? note : (degree == '1' ? 'root' : degree),
            style: PcFonts.style(size: 11, color: root ? const Color(0xFF5A5650) : Pc.muted),
          ),
        ],
      ),
    );
  }
}
