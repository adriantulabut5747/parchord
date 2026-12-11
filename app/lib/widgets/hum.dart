import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../tuner/tuner_controller.dart';

/// Hum, parchord's mascot: a drop of blue glass that hums along with your
/// strings.
///
/// This is a 2D stand-in drawn in code, following the mockups, until the
/// Blender renders or Rive file from the plan are ready.
class Hum extends StatefulWidget {
  const Hum({super.key, this.mood = HumMood.listening, this.size = 160});

  final HumMood mood;
  final double size;

  @override
  State<Hum> createState() => _HumState();
}

class _HumState extends State<Hum> with SingleTickerProviderStateMixin {
  // 28.8 s is a whole number of both loops: the 3.2 s float and 1.8 s rings.
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 28800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (widget.mood) {
      HumMood.listening => 'Hum, listening',
      HumMood.flat => 'Hum, drooping because the string is flat',
      HumMood.sharp => 'Hum, stretched up because the string is sharp',
      HumMood.inTune => 'Hum, smiling because the string is in tune',
    };
    return Semantics(
      label: label,
      image: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: TweenAnimationBuilder<HumShape>(
          tween: HumShapeTween(end: HumShape.of(widget.mood)),
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          builder: (context, shape, _) => AnimatedBuilder(
            animation: _clock,
            builder: (context, _) => CustomPaint(
              painter: HumPainter(shape: shape, seconds: _clock.value * 28.8),
            ),
          ),
        ),
      ),
    );
  }
}

/// Every number that changes between Hum's moods, so moods blend smoothly.
@immutable
class HumShape {
  const HumShape({
    required this.rx,
    required this.ry,
    required this.cy,
    required this.eyeH,
    required this.eyeY,
    required this.eyeLX,
    required this.eyeRX,
    required this.shadowRx,
    this.glow = 0,
    this.rings = 0,
    this.ringLavender = 0,
    this.openEyes = 1,
    this.happyFace = 0,
    this.oMouth = 0,
    this.frown = 0,
  });

  static const listening = HumShape(
    rx: 40,
    ry: 40,
    cy: 62,
    eyeH: 15,
    eyeY: 52,
    eyeLX: 45.5,
    eyeRX: 65.5,
    shadowRx: 28,
    rings: 1, //
  );
  static const flat = HumShape(
    rx: 44,
    ry: 35,
    cy: 70,
    eyeH: 8,
    eyeY: 64,
    eyeLX: 45.5,
    eyeRX: 65.5,
    shadowRx: 34,
    frown: 1, //
  );
  static const sharp = HumShape(
    rx: 36,
    ry: 45,
    cy: 57,
    eyeH: 20,
    eyeY: 46,
    eyeLX: 44,
    eyeRX: 67,
    shadowRx: 22,
    rings: 1,
    oMouth: 1, //
  );
  static const inTune = HumShape(
    rx: 40,
    ry: 40,
    cy: 62,
    eyeH: 15,
    eyeY: 52,
    eyeLX: 45.5,
    eyeRX: 65.5,
    shadowRx: 28,
    glow: 1,
    rings: 1,
    ringLavender: 1,
    openEyes: 0,
    happyFace: 1, //
  );

  static HumShape of(HumMood mood) => switch (mood) {
    HumMood.listening => listening,
    HumMood.flat => flat,
    HumMood.sharp => sharp,
    HumMood.inTune => inTune,
  };

  final double rx, ry, cy, eyeH, eyeY, eyeLX, eyeRX, shadowRx;
  final double glow, rings, ringLavender, openEyes, happyFace, oMouth, frown;

  static HumShape lerp(HumShape a, HumShape b, double t) {
    double l(double x, double y) => lerpDouble(x, y, t)!;
    return HumShape(
      rx: l(a.rx, b.rx),
      ry: l(a.ry, b.ry),
      cy: l(a.cy, b.cy),
      eyeH: l(a.eyeH, b.eyeH),
      eyeY: l(a.eyeY, b.eyeY),
      eyeLX: l(a.eyeLX, b.eyeLX),
      eyeRX: l(a.eyeRX, b.eyeRX),
      shadowRx: l(a.shadowRx, b.shadowRx),
      glow: l(a.glow, b.glow),
      rings: l(a.rings, b.rings),
      ringLavender: l(a.ringLavender, b.ringLavender),
      openEyes: l(a.openEyes, b.openEyes),
      happyFace: l(a.happyFace, b.happyFace),
      oMouth: l(a.oMouth, b.oMouth),
      frown: l(a.frown, b.frown),
    );
  }
}

class HumShapeTween extends Tween<HumShape> {
  HumShapeTween({super.begin, super.end});

  @override
  HumShape lerp(double t) => HumShape.lerp(begin ?? end!, end!, t);
}

/// Paints Hum in a 120 by 120 box, scaled to fit.
class HumPainter extends CustomPainter {
  HumPainter({required this.shape, required this.seconds});

  final HumShape shape;

  /// Time in seconds, for the float, the rings and blinking.
  final double seconds;

  static const _lavender = Color(0xFFC3CAFF);
  static const _violet = Color(0xFF9B8CFF);
  static const _face = Color(0xFFF3F3F1);

  @override
  void paint(Canvas canvas, Size size) {
    final s = shape;
    canvas.save();
    canvas.scale(size.width / 120, size.height / 120);

    // Glow when in tune.
    if (s.glow > 0.01) {
      const glowRect = Rect.fromLTWH(2, 4, 116, 116);
      canvas.drawCircle(
        const Offset(60, 62),
        58,
        Paint()
          ..shader = RadialGradient(
            colors: [
              _violet.withValues(alpha: 0.75 * s.glow),
              _violet.withValues(alpha: 0),
            ],
          ).createShader(glowRect),
      );
    }

    // Sound rings ripple out.
    if (s.rings > 0.01) {
      final ringColor = Color.lerp(_violet, _lavender, s.ringLavender)!;
      for (final delay in const [0.0, 0.9]) {
        final p = ((seconds - delay) % 1.8) / 1.8;
        final scale = 0.82 + 0.36 * p;
        final opacity = 0.75 * (1 - p) * s.rings;
        canvas.drawCircle(
          const Offset(60, 62),
          50 * scale,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = ringColor.withValues(alpha: opacity),
        );
      }
    }

    // Shadow on the ground.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(60, 112), width: s.shadowRx * 2, height: 8),
      Paint()..color = const Color(0x66000000),
    );

    // Body floats gently.
    final float = -2 + -2 * math.sin(seconds / 3.2 * 2 * math.pi);
    canvas.translate(0, float);

    final body = Rect.fromCenter(center: Offset(60, s.cy), width: s.rx * 2, height: s.ry * 2);
    canvas.drawOval(
      body,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.28, -0.4),
          radius: 0.78,
          colors: [Color(0xFFC3CAFF), Color(0xFF7884FF), Color(0xFF3446F0), Color(0xFF1F27A8)],
          stops: [0, 0.35, 0.75, 1],
        ).createShader(body),
    );
    canvas.drawOval(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = _lavender.withValues(alpha: 0.65),
    );

    // One bright highlight, top left.
    final shine = Offset(60 - s.rx * 0.42, s.cy - s.ry * 0.5);
    canvas.save();
    canvas.translate(shine.dx, shine.dy);
    canvas.rotate(-30 * math.pi / 180);
    const shineRect = Rect.fromLTWH(-14, -9, 28, 18);
    canvas.drawOval(
      shineRect,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0xE6FFFFFF), Color(0x00FFFFFF)])
            .createShader(shineRect),
    );
    canvas.restore();

    // Two pill eyes, blinking now and then.
    if (s.openEyes > 0.01) {
      final blinkPhase = seconds % 4.3;
      final blink = blinkPhase < 0.14 ? 0.15 : 1.0;
      final h = s.eyeH * blink;
      final y = s.eyeY + (s.eyeH - h) / 2;
      final eyePaint = Paint()..color = _face.withValues(alpha: s.openEyes);
      for (final x in [s.eyeLX, s.eyeRX]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x, y, 9, h), const Radius.circular(4.5)),
          eyePaint,
        );
      }
    }

    final dy = s.cy - 62;
    Paint stroke(double width, double alpha) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = _face.withValues(alpha: alpha);

    // In tune: happy closed eyes and a small smile.
    if (s.happyFace > 0.01) {
      final p = stroke(4.5, s.happyFace);
      canvas.drawPath(
        Path()
          ..moveTo(44, 62 + dy)
          ..quadraticBezierTo(49.5, 53 + dy, 55, 62 + dy),
        p,
      );
      canvas.drawPath(
        Path()
          ..moveTo(65, 62 + dy)
          ..quadraticBezierTo(70.5, 53 + dy, 76, 62 + dy),
        p,
      );
      canvas.drawPath(
        Path()
          ..moveTo(53, 74 + dy)
          ..quadraticBezierTo(60, 80 + dy, 67, 74 + dy),
        stroke(3, s.happyFace),
      );
    }

    // Sharp: a small "o".
    if (s.oMouth > 0.01) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(60, s.cy + 23), width: 7, height: 9),
        Paint()..color = _face.withValues(alpha: s.oMouth),
      );
    }

    // Flat: a slight frown.
    if (s.frown > 0.01) {
      final y = s.cy + 11;
      canvas.drawPath(
        Path()
          ..moveTo(54, y)
          ..quadraticBezierTo(60, y - 4, 66, y),
        stroke(3, s.frown),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(HumPainter old) => old.seconds != seconds || old.shape != shape;
}
