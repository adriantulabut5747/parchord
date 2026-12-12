import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/mic.dart';
import '../recorder/looper.dart';
import '../theme/parchord_theme.dart';
import '../widgets/soft_glow.dart';
import '../widgets/still_cache.dart';

/// Looper: a loop pedal you stomp with your thumb. The ring of lights
/// around it shows where you are in the loop.
class LooperScreen extends StatefulWidget {
  const LooperScreen({super.key, required this.looper});

  final Looper looper;

  @override
  State<LooperScreen> createState() => _LooperScreenState();
}

class _LooperScreenState extends State<LooperScreen> with SingleTickerProviderStateMixin {
  Looper get looper => widget.looper;
  late final Ticker _ticker = createTicker(_tick);
  final _phase = ValueNotifier<double>(0);
  final _pulse = ValueNotifier<double>(0);
  final _pedal = PedalCaches();
  late final AppLifecycleListener _life = AppLifecycleListener(onPause: _paused);

  // The speaker's position, read now and then and run forward in between.
  int _basePos = 0;
  Duration _baseAt = Duration.zero;
  Duration _now = Duration.zero;
  Duration _lastPoll = -const Duration(seconds: 1);
  bool _polling = false;
  double _press = 0;

  bool get _running =>
      looper.state == LooperState.recording ||
      looper.state == LooperState.playing ||
      looper.state == LooperState.overdubbing;

  @override
  void initState() {
    super.initState();
    looper.addListener(_changed);
    _life;
    _changed();
  }

  void _paused() {
    if (looper.state == LooperState.recording) {
      looper.clear();
    } else if (_running) {
      looper.stop();
    }
  }

  void _changed() {
    if (_running && !_ticker.isActive) {
      _lastPoll = -const Duration(seconds: 1);
      _ticker.start();
    } else if (!_running && _ticker.isActive) {
      _ticker.stop();
      _pulse.value = 0;
      if (looper.state != LooperState.stopped) _phase.value = 0;
    }
    if (mounted) setState(() {});
  }

  void _tick(Duration elapsed) {
    _now = elapsed;
    _pulse.value = 0.5 + 0.5 * math.sin(elapsed.inMilliseconds / 180);
    if (looper.state == LooperState.recording) {
      // The first pass has no length yet; the ring goes round every 4 seconds.
      _phase.value = (looper.recordedSeconds / 4) % 1;
      return;
    }
    final length = looper.length;
    if (length == 0) return;
    if (elapsed - _lastPoll > const Duration(milliseconds: 120) && !_polling) {
      _lastPoll = elapsed;
      _polling = true;
      unawaited(
        looper.speaker.loopPosition().then((pos) {
          _polling = false;
          if (pos == null || !mounted) return;
          _basePos = pos;
          _baseAt = _now;
        }),
      );
    }
    final run = (_now - _baseAt).inMicroseconds / 1e6 * looper.speaker.sampleRate;
    _phase.value = ((_basePos + run) % length) / length;
  }

  Future<void> _stomp() async {
    HapticFeedback.heavyImpact();
    setState(() => _press = 1);
    Timer(const Duration(milliseconds: 120), () {
      if (mounted) setState(() => _press = 0);
    });
    if (looper.permission == MicPermission.blocked) {
      await looper.source.openSettings();
      return;
    }
    _baseAt = _now;
    _basePos = 0;
    await looper.press();
  }

  @override
  void dispose() {
    _pedal.dispose();
    looper.removeListener(_changed);
    // Leaving the pedal stops it; the loop stays for next time.
    _paused();
    _life.dispose();
    _ticker.dispose();
    _phase.dispose();
    _pulse.dispose();
    super.dispose();
  }

  (String, String) get _words => switch (looper.state) {
    LooperState.empty => ('Stomp to record', 'Play a phrase, then stomp again to loop it.'),
    LooperState.asking => ('Waiting for the microphone', 'Allow it and stomp again.'),
    LooperState.recording => (
      'Recording ${looper.recordedSeconds.toStringAsFixed(1)} s',
      'Stomp on the last beat to close the loop.',
    ),
    LooperState.playing => (_layers, 'Stomp to add a layer. It stops itself after one pass.'),
    LooperState.overdubbing => ('Adding a layer', 'Play over the loop. It ends after one pass.'),
    LooperState.stopped => ('Stopped', 'Stomp to add a layer, or play it again.'),
  };

  String get _layers {
    final n = looper.layerCount;
    return 'Looping ${looper.seconds.toStringAsFixed(1)} s, ${n == 1 ? '1 layer' : '$n layers'}';
  }

  @override
  Widget build(BuildContext context) {
    final (title, line) = _words;
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final pedalW = wide
            ? (c.maxHeight * 0.5).clamp(220.0, 300.0)
            : (c.maxWidth * 0.66).clamp(200.0, 270.0).toDouble();
        final pedal = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: PcFonts.display(30)
                        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    line,
                    textAlign: TextAlign.center,
                    style: PcFonts.style(size: 14, color: Pc.muted, height: 1.35),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Semantics(
              button: true,
              label: switch (looper.state) {
                LooperState.recording => 'Close the loop',
                LooperState.playing || LooperState.stopped => 'Record a layer',
                LooperState.overdubbing => 'Finish the layer',
                _ => 'Start recording',
              },
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _stomp,
                child: SizedBox(
                  width: pedalW,
                  height: pedalW * 1.42,
                  child: CustomPaint(
                    painter: _PedalPainter(
                      state: looper.state,
                      phase: _phase,
                      pulse: _pulse,
                      press: _press,
                      dub: looper.state == LooperState.overdubbing ? looper.dubProgress : 0,
                      layers: looper.layerCount,
                      caches: _pedal,
                      pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
        final controls = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (looper.permission != null && looper.permission != MicPermission.granted) ...[
              _MicNote(blocked: looper.permission == MicPermission.blocked, onTap: _stomp),
              const SizedBox(height: 14),
            ],
            Row(
              children: [
                Expanded(
                  child: _PillButton(
                    label: 'Undo layer',
                    enabled: looper.layerCount > 0 || looper.state == LooperState.recording,
                    onTap: looper.undo,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PillButton(
                    label: looper.state == LooperState.stopped ? 'Play' : 'Stop',
                    enabled: looper.layerCount > 0,
                    onTap: looper.state == LooperState.stopped ? looper.play : looper.stop,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PillButton(
                    label: 'Clear',
                    enabled: looper.state != LooperState.empty,
                    danger: true,
                    onTap: looper.clear,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Timing(looper: looper),
          ],
        );
        if (wide) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(40, 0, 40, 16),
                child: Row(
                  children: [
                    Expanded(child: Center(child: pedal)),
                    const SizedBox(width: 48),
                    Expanded(
                      child: Center(child: SingleChildScrollView(child: controls)),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [pedal, const SizedBox(height: 24), controls],
          ),
        );
      },
    );
  }
}

/// A stomp box: a painted aluminium case with screws, a status light, the
/// ring of lights and a chrome footswitch.
class _PedalPainter extends CustomPainter {
  _PedalPainter({
    required this.state,
    required this.phase,
    required this.pulse,
    required this.press,
    required this.dub,
    required this.layers,
    required this.caches,
    required this.pixelRatio,
  }) : super(repaint: Listenable.merge([phase, pulse]));

  final PedalCaches caches;
  final double pixelRatio;

  final LooperState state;
  final ValueListenable<double> phase;
  final ValueListenable<double> pulse;
  final double press;
  final double dub;
  final int layers;

  static const _red = Color(0xFFFF5A48);
  static const _green = Color(0xFF7CE3A1);

  Color get _led => switch (state) {
    LooperState.recording || LooperState.overdubbing => _red,
    LooperState.playing => _green,
    LooperState.stopped => const Color(0xFFFFC56B),
    _ => const Color(0xFF3A3B44),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Everything that only changes with the layer count is drawn once and
    // kept: the case, its 900 specks of powder coat, the screws, the labels,
    // the sockets of the ring lights and the hex nut. Each frame adds only
    // the lights and the switch cap on top.
    caches.base.paint(canvas, size, pixelRatio, layers, (canvas) => _still(canvas, size), pad: 36);

    // Status light.
    final ledC = Offset(w / 2, h * 0.075);
    final lit = state != LooperState.empty && state != LooperState.asking;
    final glow = state == LooperState.recording || state == LooperState.overdubbing
        ? 0.6 + 0.4 * pulse.value
        : 1.0;
    if (lit) paintSoftGlow(canvas, ledC, w * 0.06, 10, _led.withValues(alpha: 0.5 * glow));
    canvas.drawCircle(ledC, w * 0.028, Paint()..color = const Color(0xFF0B0C14));
    canvas.drawCircle(
      ledC,
      w * 0.021,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: [
            Color.lerp(_led, Colors.white, lit ? 0.55 : 0.1)!,
            lit ? _led : const Color(0xFF24252C),
          ],
        ).createShader(Rect.fromCircle(center: ledC, radius: w * 0.021)),
    );

    // Ring of lights around the switch; the dark sockets are in the still layer.
    final c = Offset(w / 2, h * 0.585);
    final ringR = w * 0.33;
    const n = 32;
    final p = phase.value;
    final head = (p * n).floor();
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i / n * math.pi * 2;
      final o = c + Offset(math.cos(a), math.sin(a)) * ringR;
      Color color;
      var alpha = 0.0;
      switch (state) {
        case LooperState.recording:
          // A comet of red chasing round.
          final back = (head - i) % n;
          alpha = back < 10 ? 1 - back / 10 : 0;
          color = _red;
        case LooperState.playing:
        case LooperState.stopped:
          alpha = i <= head ? 0.85 : 0.0;
          if (i == head) alpha = 1;
          color = state == LooperState.stopped ? const Color(0xFFFFC56B) : _green;
          if (state == LooperState.stopped) alpha *= 0.5;
        case LooperState.overdubbing:
          alpha = i <= head ? 0.9 : 0.0;
          color = _red;
          if (i / n <= dub && i > head) {
            alpha = 0.3;
          }
        default:
          color = Pc.accent;
      }
      if (alpha > 0) {
        paintSoftGlow(canvas, o, w * 0.03, 4, color.withValues(alpha: 0.35 * alpha));
        canvas.drawCircle(o, w * 0.012, Paint()..color = color.withValues(alpha: alpha));
      }
    }

    // The chrome cap, pushed down a touch when hit. At rest it is kept too.
    if (press == 0) {
      caches.cap.paint(canvas, size, pixelRatio, 'cap', (canvas) => _cap(canvas, size), pad: 12);
    } else {
      _cap(canvas, size);
    }
  }

  void _still(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(4, 4, w - 8, h - 10),
      Radius.circular(w * 0.09),
    );
    // Drop shadow and the case.
    canvas.drawRRect(
      body.shift(const Offset(0, 8)),
      Paint()
        ..color = const Color(0x99000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A47D8), Color(0xFF2632B4), Color(0xFF18207A)],
          stops: [0, 0.55, 1],
        ).createShader(body.outerRect),
    );
    // Powder-coat speckle, fixed so it doesn't crawl.
    final rnd = math.Random(7);
    final speck = Paint();
    canvas.save();
    canvas.clipRRect(body);
    for (var i = 0; i < 900; i++) {
      speck.color = (rnd.nextBool() ? const Color(0xFFFFFFFF) : const Color(0xFF000000)).withValues(
        alpha: 0.035 + rnd.nextDouble() * 0.04,
      );
      canvas.drawCircle(Offset(rnd.nextDouble() * w, rnd.nextDouble() * h), 0.7, speck);
    }
    canvas.restore();
    // Bevel.
    canvas.drawRRect(
      body.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x55FFFFFF), Color(0x00FFFFFF), Color(0x66000000)],
        ).createShader(body.outerRect),
    );
    // Screws.
    for (final o in [
      Offset(w * 0.12, h * 0.06),
      Offset(w * 0.88, h * 0.06),
      Offset(w * 0.12, h * 0.93),
      Offset(w * 0.88, h * 0.93),
    ]) {
      _screw(canvas, o, w * 0.03);
    }

    // Name plate.
    final name = TextPainter(
      text: TextSpan(
        children: [
          TextSpan(
            text: 'HUM',
            style: PcFonts.style(
              size: w * 0.072,
              weight: FontWeight.w600,
              letterSpacingEm: 0.12,
              color: const Color(0xFFF3F3F1),
            ),
          ),
          TextSpan(
            text: '  LOOP',
            style: PcFonts.style(
              size: w * 0.072,
              weight: FontWeight.w300,
              letterSpacingEm: 0.12,
              color: const Color(0xCCC3CAFF),
            ),
          ),
        ],
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    name.paint(canvas, Offset((w - name.width) / 2, h * 0.135));
    final sub = TextPainter(
      text: TextSpan(
        text: layers == 0 ? 'EMPTY' : 'LAYERS  $layers',
        style: PcFonts.style(
          size: w * 0.038,
          weight: FontWeight.w500,
          letterSpacingEm: 0.22,
          color: const Color(0x99F3F3F1),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    sub.paint(canvas, Offset((w - sub.width) / 2, h * 0.135 + name.height + 2));

    final c = Offset(w / 2, h * 0.585);
    final ringR = w * 0.33;
    canvas.drawCircle(c, ringR + w * 0.045, Paint()..color = const Color(0x40000000));
    const n = 32;
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i / n * math.pi * 2;
      final o = c + Offset(math.cos(a), math.sin(a)) * ringR;
      canvas.drawCircle(o, w * 0.016, Paint()..color = const Color(0xFF0B0C14));
      canvas.drawCircle(o, w * 0.011, Paint()..color = const Color(0xFF2A2C3A));
    }
    // Footswitch: hex nut, then the chrome cap, pushed down a touch when hit.
    final nutR = w * 0.2;
    final nut = Path();
    for (var i = 0; i < 6; i++) {
      final a = math.pi / 6 + i * math.pi / 3;
      final pt = c + Offset(math.cos(a), math.sin(a)) * nutR;
      i == 0 ? nut.moveTo(pt.dx, pt.dy) : nut.lineTo(pt.dx, pt.dy);
    }
    nut.close();
    canvas.drawPath(
      nut.shift(const Offset(0, 4)),
      Paint()
        ..color = const Color(0x88000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      nut,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD9DCE4), Color(0xFF7A7F8C), Color(0xFFB9BDC8)],
        ).createShader(Rect.fromCircle(center: c, radius: nutR)),
    );
    // Labels under the switch.
    final foot = TextPainter(
      text: TextSpan(
        text: 'REC  ·  PLAY  ·  DUB',
        style: PcFonts.style(
          size: w * 0.034,
          weight: FontWeight.w500,
          letterSpacingEm: 0.16,
          color: const Color(0x8CF3F3F1),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    foot.paint(canvas, Offset((w - foot.width) / 2, h * 0.895 - foot.height / 2));
  }

  void _cap(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final c = Offset(w / 2, h * 0.585);
    final capR = w * 0.135 * (1 - press * 0.04);
    final capC = c + Offset(0, press * 2);
    canvas.drawCircle(
      capC + const Offset(0, 3),
      capR,
      Paint()
        ..color = const Color(0x99000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(
      capC,
      capR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.1,
          colors: [
            const Color(0xFFFFFFFF),
            Color.lerp(const Color(0xFFB7BBC6), const Color(0xFF8D919D), press)!,
            const Color(0xFF4E525D),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: capC, radius: capR)),
    );
    // Machined rings on the cap.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (var i = 1; i <= 4; i++) {
      ring.color = (i.isEven ? const Color(0xFFFFFFFF) : const Color(0xFF000000)).withValues(
        alpha: 0.08,
      );
      canvas.drawCircle(capC, capR * i / 5, ring);
    }
  }

  void _screw(Canvas canvas, Offset o, double r) {
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.4, -0.4),
          colors: [Color(0xFFE8EAF0), Color(0xFF6C707C)],
        ).createShader(Rect.fromCircle(center: o, radius: r)),
    );
    final slot = Paint()
      ..color = const Color(0xFF2A2C34)
      ..strokeWidth = r * 0.28
      ..strokeCap = StrokeCap.round;
    final d = Offset(math.cos(0.6), math.sin(0.6)) * r * 0.62;
    canvas.drawLine(o - d, o + d, slot);
  }

  @override
  bool shouldRepaint(_PedalPainter old) =>
      old.state != state || old.press != press || old.dub != dub || old.layers != layers;
}

/// The pedal's still layers, kept between frames: see [StillCache].
class PedalCaches {
  final base = StillCache();
  final cap = StillCache();

  void dispose() {
    base.dispose();
    cap.dispose();
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final bool enabled;
  final bool danger;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: danger ? const Color(0xFFFF8A7D) : Pc.text,
          disabledForegroundColor: Pc.muted.withValues(alpha: 0.8),
          side: BorderSide(color: enabled ? Pc.border : const Color(0x1AF3F3F1)),
          backgroundColor: enabled ? Pc.surface : Colors.transparent,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          textStyle: PcFonts.style(size: 14, weight: FontWeight.w500),
        ),
        onPressed: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
      ),
    );
  }
}

class _MicNote extends StatelessWidget {
  const _MicNote({required this.blocked, required this.onTap});

  final bool blocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: Pc.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Pc.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              blocked
                  ? 'The looper needs the microphone. Turn it on for parchord in settings.'
                  : 'The looper needs the microphone to hear you.',
              style: PcFonts.style(size: 13, color: Pc.muted, height: 1.35),
            ),
          ),
          TextButton(
            onPressed: onTap,
            child: Text(
              blocked ? 'Open settings' : 'Allow',
              style: PcFonts.style(size: 14, weight: FontWeight.w500, color: Pc.accent),
            ),
          ),
        ],
      ),
    );
  }
}

/// Moves new layers earlier to make up for the phone's own delay.
class _Timing extends StatelessWidget {
  const _Timing({required this.looper});

  final Looper looper;

  @override
  Widget build(BuildContext context) {
    Widget side(String tooltip, String glyph, int delta) => Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: InkResponse(
          radius: 24,
          onTap: () {
            HapticFeedback.selectionClick();
            looper.setLatency(looper.latencyMs + delta);
          },
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Text(glyph, style: PcFonts.style(size: 20))),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(
        color: Pc.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Pc.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Layer timing', style: PcFonts.style(size: 15)),
                const SizedBox(height: 2),
                Text(
                  'If new layers land late, raise this.',
                  style: PcFonts.style(size: 12, color: Pc.muted, height: 1.3),
                ),
              ],
            ),
          ),
          side('Less correction', '−', -10),
          Semantics(
            label: 'Layer timing ${looper.latencyMs} milliseconds',
            excludeSemantics: true,
            child: SizedBox(
              width: 64,
              child: Text(
                '${looper.latencyMs} ms',
                textAlign: TextAlign.center,
                style: PcFonts.style(
                  size: 15,
                  weight: FontWeight.w500,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ),
          side('More correction', '+', 10),
        ],
      ),
    );
  }
}
