import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../metronome/metronome.dart';
import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart' show HumMood;
import '../widgets/chrome.dart';
import '../widgets/hum.dart';
import '../widgets/pendulum.dart';

/// The metronome: a wooden pyramid metronome whose arm swings on the beat,
/// the tempo with its Italian name, the beats of the bar, and tap tempo.
class MetronomeScreen extends StatefulWidget {
  const MetronomeScreen({super.key, required this.metronome});

  final Metronome metronome;

  @override
  State<MetronomeScreen> createState() => _MetronomeScreenState();
}

class _MetronomeScreenState extends State<MetronomeScreen> with SingleTickerProviderStateMixin {
  Metronome get m => widget.metronome;
  late final Ticker _ticker = createTicker(_tick);

  /// Arm swing (-1 to 1), click glow and the beat that's lit.
  final _arm = ValueNotifier<double>(0);
  final _flash = ValueNotifier<double>(0);
  final _beat = ValueNotifier<int>(-1);
  Duration _last = Duration.zero;
  int _lastBeat = -1;
  double _dragCarry = 0;

  @override
  void initState() {
    super.initState();
    m.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(MetronomeScreen old) {
    super.didUpdateWidget(old);
    if (old.metronome != m) {
      old.metronome.removeListener(_sync);
      m.addListener(_sync);
    }
  }

  void _sync() {
    if ((m.playing || _arm.value.abs() > 0.001) && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    if (!m.playing) {
      _beat.value = -1;
      _lastBeat = -1;
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final p = m.position;
    if (p == null) {
      // Stopped: the arm settles back to the middle.
      _arm.value *= math.exp(-dt * 7);
      _flash.value *= math.exp(-dt * 8);
      if (_arm.value.abs() < 0.002 && _flash.value < 0.01) {
        _arm.value = 0;
        _flash.value = 0;
        _ticker.stop();
      }
      return;
    }
    // At each click the arm is at the end of its swing, like a conductor's
    // baton landing on the beat.
    _arm.value = reduce ? 0 : -math.cos(math.pi * (p.beatsSinceStart + p.phase));
    _flash.value = math.exp(-p.phase * m.beatSeconds * 9);
    if (p.beatsSinceStart != _lastBeat) {
      _lastBeat = p.beatsSinceStart;
      _beat.value = p.beat;
      if (m.levels[p.beat] == BeatLevel.accent) HapticFeedback.selectionClick();
    }
  }

  @override
  void dispose() {
    m.removeListener(_sync);
    _ticker.dispose();
    _arm.dispose();
    _flash.dispose();
    _beat.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d) {
    // Drag up or right to speed up: one beat per minute for every 6 points.
    _dragCarry += d.delta.dx - d.delta.dy;
    final steps = (_dragCarry / 6).truncate();
    if (steps != 0) {
      _dragCarry -= steps * 6;
      m.nudge(steps);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) => LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 720;
          final pendulum = _Pendulum(
            metronome: m,
            arm: _arm,
            flash: _flash,
            beat: _beat,
            height: wide
                ? (c.maxHeight * 0.78).clamp(260.0, 460.0)
                : (c.maxHeight * (c.maxHeight < 600 ? 0.25 : 0.36)).clamp(120.0, 300.0),
          );
          final tempo = _Tempo(
            metronome: m,
            onDrag: _drag,
            size: wide ? 112 : (c.maxHeight < 600 ? 64 : 84),
          );
          final compact = !wide && c.maxHeight < 600;
          final controls = _Controls(metronome: m, beat: _beat, flash: _flash, compact: compact);
          if (wide) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(40, 8, 40, 16),
                  child: Row(
                    children: [
                      Expanded(child: Center(child: pendulum)),
                      const SizedBox(width: 40),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [tempo, const SizedBox(height: 28), controls],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  tempo,
                  const SizedBox(height: 8),
                  pendulum,
                  const SizedBox(height: 12),
                  controls,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Tempo extends StatelessWidget {
  const _Tempo({required this.metronome, required this.onDrag, required this.size});

  final Metronome metronome;
  final GestureDragUpdateCallback onDrag;
  final double size;

  @override
  Widget build(BuildContext context) {
    final m = metronome;
    final (name, meaning) = Metronome.tempoName(m.bpm);
    final number = Semantics(
      label: 'Tempo',
      value: '${m.bpm} beats per minute, $name',
      increasedValue: '${math.min(m.bpm + 1, Metronome.maxBpm)} beats per minute',
      decreasedValue: '${math.max(m.bpm - 1, Metronome.minBpm)} beats per minute',
      onIncrease: () => m.nudge(1),
      onDecrease: () => m.nudge(-1),
      child: GestureDetector(
        onVerticalDragUpdate: onDrag,
        onHorizontalDragUpdate: onDrag,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${m.bpm}',
                  style: PcFonts.display(size)
                      .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                Padding(
                  padding: EdgeInsets.only(left: 6, bottom: size * 0.17),
                  child: Text(
                    'bpm',
                    style: PcFonts.style(size: size > 100 ? 20 : 17, color: Pc.accent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text.rich(
                key: ValueKey(name),
                TextSpan(
                  children: [
                    TextSpan(
                      text: name,
                      style: PcFonts.style(size: 17, color: Pc.text),
                    ),
                    TextSpan(
                      text: '  ·  $meaning',
                      style: PcFonts.style(size: 15, color: Pc.muted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        _HoldButton(tooltip: 'Slower', onStep: () => m.nudge(-1), icon: _Glyph.minus),
        Expanded(child: number),
        _HoldButton(tooltip: 'Faster', onStep: () => m.nudge(1), icon: _Glyph.plus),
      ],
    );
  }
}

enum _Glyph { minus, plus }

/// A round step button that keeps stepping while held.
class _HoldButton extends StatefulWidget {
  const _HoldButton({required this.tooltip, required this.onStep, required this.icon});

  final String tooltip;
  final VoidCallback onStep;
  final _Glyph icon;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  bool _held = false;

  Future<void> _hold() async {
    _held = true;
    await Future<void>.delayed(const Duration(milliseconds: 420));
    var wait = 110;
    while (_held && mounted) {
      widget.onStep();
      await Future<void>.delayed(Duration(milliseconds: wait));
      wait = math.max(40, wait - 8);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPressStart: (_) => _hold(),
      onLongPressEnd: (_) => _held = false,
      onLongPressCancel: () => _held = false,
      child: CircleIconButton(
        tooltip: widget.tooltip,
        onPressed: widget.onStep,
        child: CustomPaint(size: const Size(14, 14), painter: _GlyphPainter(widget.icon)),
      ),
    );
  }

  @override
  void dispose() {
    _held = false;
    super.dispose();
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph);
  final _Glyph glyph;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Pc.text
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final c = size.center(Offset.zero);
    canvas.drawLine(c.translate(-6, 0), c.translate(6, 0), p);
    if (glyph == _Glyph.plus) canvas.drawLine(c.translate(0, -6), c.translate(0, 6), p);
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph;
}

class _Pendulum extends StatelessWidget {
  const _Pendulum({
    required this.metronome,
    required this.arm,
    required this.flash,
    required this.beat,
    required this.height,
  });

  final Metronome metronome;
  final ValueNotifier<double> arm;
  final ValueNotifier<double> flash;
  final ValueNotifier<int> beat;
  final double height;

  @override
  Widget build(BuildContext context) {
    final m = metronome;
    return Semantics(
      button: true,
      label: m.playing ? 'Metronome playing. Tap to stop.' : 'Metronome. Tap to start.',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: m.toggle,
        child: Center(
          child: SizedBox(
            height: height,
            width: height * 0.82,
            child: RepaintBoundary(child: CustomPaint(painter: _LivePendulum(m, arm, flash, beat))),
          ),
        ),
      ),
    );
  }
}

/// Reads the live values each frame without rebuilding the widget tree.
class _LivePendulum extends CustomPainter {
  _LivePendulum(this.m, this.arm, this.flash, this.beat)
    : super(repaint: Listenable.merge([arm, flash, beat]));

  final Metronome m;
  final ValueNotifier<double> arm;
  final ValueNotifier<double> flash;
  final ValueNotifier<int> beat;

  @override
  void paint(Canvas canvas, Size size) {
    final b = beat.value;
    PendulumPainter(
      bpm: m.bpm.toDouble(),
      angle: arm.value,
      flash: b < 0 || m.levels[b % m.beats] == BeatLevel.silent ? 0 : flash.value,
      accent: b >= 0 && m.levels[b % m.beats] == BeatLevel.accent,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_LivePendulum old) => true;
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.metronome,
    required this.beat,
    required this.flash,
    required this.compact,
  });

  final Metronome metronome;
  final ValueNotifier<int> beat;
  final ValueNotifier<double> flash;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final m = metronome;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The beats of the bar. Tap one to change how loud it is.
        ValueListenableBuilder<int>(
          valueListenable: beat,
          builder: (context, lit, _) => Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < m.beats; i++)
                _BeatDot(index: i, level: m.levels[i], lit: lit == i, onTap: () => m.cycleLevel(i)),
            ],
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 8),
          Text(
            'Tap a beat to make it an accent, normal or silent.',
            textAlign: TextAlign.center,
            style: PcFonts.style(size: 13, color: Pc.muted),
          ),
        ],
        SizedBox(height: compact ? 8 : 18),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Stepper(
                label: '${m.beats}',
                caption: m.beats == 1 ? 'beat' : 'beats',
                onMinus: m.beats > 1 ? () => m.setBeats(m.beats - 1) : null,
                onPlus: m.beats < 12 ? () => m.setBeats(m.beats + 1) : null,
              ),
              const SizedBox(width: 14),
              for (final s in Subdivision.all)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: _SubdivisionPill(
                    subdivision: s,
                    selected: m.subdivision == s.count,
                    onTap: () => m.setSubdivision(s.count),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: compact ? 12 : 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _TapButton(metronome: m),
            const SizedBox(width: 20),
            _PlayButton(playing: m.playing, onTap: m.toggle),
            const SizedBox(width: 20),
            // Hum nods along on every click.
            SizedBox(
              width: 76,
              height: 76,
              child: ValueListenableBuilder<double>(
                valueListenable: flash,
                builder: (context, f, child) =>
                    Transform.translate(offset: Offset(0, -7 * f), child: child),
                child: Center(
                  child: Hum(mood: m.playing ? HumMood.inTune : HumMood.listening, size: 54),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BeatDot extends StatelessWidget {
  const _BeatDot({
    required this.index,
    required this.level,
    required this.lit,
    required this.onTap,
  });

  final int index;
  final BeatLevel level;
  final bool lit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = level == BeatLevel.accent ? 30.0 : 22.0;
    return Semantics(
      button: true,
      label: 'Beat ${index + 1}, ${level.label}',
      hint: 'Tap to change',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              curve: Curves.easeOut,
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: switch (level) {
                  BeatLevel.accent => lit ? Pc.text : Pc.accent.withValues(alpha: 0.85),
                  BeatLevel.normal => lit ? Pc.accent : Pc.blue.withValues(alpha: 0.55),
                  BeatLevel.silent => Colors.transparent,
                },
                border: level == BeatLevel.silent
                    ? Border.all(color: lit ? Pc.accent : Pc.border, width: 1.4)
                    : null,
                boxShadow: lit && level != BeatLevel.silent
                    ? const [BoxShadow(color: Color(0xAA3446F0), blurRadius: 18, spreadRadius: 2)]
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.label, required this.caption, this.onMinus, this.onPlus});

  final String label;
  final String caption;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  Widget _side(String tooltip, _Glyph g, VoidCallback? onTap) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      enabled: onTap != null,
      label: tooltip,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: SizedBox.square(
          dimension: 40,
          child: Opacity(
            opacity: onTap == null ? 0.3 : 1,
            child: Center(
              child: CustomPaint(size: const Size(12, 12), painter: _GlyphPainter(g)),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: ShapeDecoration(
        shape: StadiumBorder(side: BorderSide(color: Pc.border)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _side('Fewer beats', _Glyph.minus, onMinus),
          Semantics(
            label: '$label $caption in a bar',
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(label, style: PcFonts.style(size: 17, weight: FontWeight.w500)),
                const SizedBox(width: 4),
                Text(caption, style: PcFonts.style(size: 13, color: Pc.muted)),
              ],
            ),
          ),
          _side('More beats', _Glyph.plus, onPlus),
        ],
      ),
    );
  }
}

class _SubdivisionPill extends StatelessWidget {
  const _SubdivisionPill({required this.subdivision, required this.selected, required this.onTap});

  final Subdivision subdivision;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Pc.onAccent : Pc.text.withValues(alpha: 0.8);
    return Tooltip(
      message: subdivision.name,
      child: Semantics(
        button: true,
        selected: selected,
        label: subdivision.name,
        excludeSemantics: true,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: 42,
          height: 42,
          decoration: ShapeDecoration(
            shape: CircleBorder(side: BorderSide(color: selected ? Pc.text : Pc.border)),
            color: selected ? Pc.text : Colors.transparent,
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Center(
                child: CustomPaint(
                  size: Size(subdivision.count == 1 ? 10 : 8.0 + subdivision.count * 4, 22),
                  painter: NoteGlyphPainter(subdivision.count, color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TapButton extends StatefulWidget {
  const _TapButton({required this.metronome});
  final Metronome metronome;

  @override
  State<_TapButton> createState() => _TapButtonState();
}

class _TapButtonState extends State<_TapButton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final taps = widget.metronome.tapCount;
    return Semantics(
      button: true,
      label: 'Tap tempo',
      hint: 'Tap along with the music',
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) {
          widget.metronome.tap();
          HapticFeedback.lightImpact();
          _pulse.forward(from: 0);
        },
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final t = Curves.easeOut.transform(_pulse.value);
            return Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Color.lerp(Pc.accent, Pc.border, t)!, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Pc.blue.withValues(alpha: 0.45 * (1 - t)),
                    blurRadius: 24,
                    spreadRadius: 6 * (1 - t),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: child,
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Tap', style: PcFonts.style(size: 17, weight: FontWeight.w500)),
              Text(
                taps < 2 ? 'tempo' : '$taps taps',
                style: PcFonts.style(size: 11, color: Pc.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The big glass play button, in the blue of the pick.
class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.playing, required this.onTap});

  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: playing ? 'Stop' : 'Start',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 88,
          height: 88,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: Alignment(-0.35, -0.45),
              radius: 1.05,
              colors: [Color(0xFF9AA2FF), Pc.blue, Color(0xFF1F27A8)],
              stops: [0, 0.55, 1],
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0x993446F0),
                blurRadius: 36,
                offset: Offset(0, 14),
                spreadRadius: -6,
              ),
              BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8)),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Specular highlight, like the glass pick.
              Positioned(
                top: 12,
                left: 20,
                child: Container(
                  width: 26,
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x88FFFFFF), Color(0x00FFFFFF)],
                    ),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: CustomPaint(
                  key: ValueKey(playing),
                  size: const Size(28, 28),
                  painter: _PlayGlyph(playing),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayGlyph extends CustomPainter {
  _PlayGlyph(this.playing);
  final bool playing;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Pc.text;
    if (playing) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: size.center(Offset.zero), width: 20, height: 20),
          const Radius.circular(4),
        ),
        p,
      );
    } else {
      final path = Path()
        ..moveTo(size.width * 0.3, size.height * 0.16)
        ..lineTo(size.width * 0.86, size.height * 0.5)
        ..lineTo(size.width * 0.3, size.height * 0.84)
        ..close();
      canvas.drawPath(
        path,
        p
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.fill,
      );
    }
  }

  @override
  bool shouldRepaint(_PlayGlyph old) => old.playing != playing;
}
