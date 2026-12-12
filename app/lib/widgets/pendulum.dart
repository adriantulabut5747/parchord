import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../metronome/metronome.dart';
import '../theme/parchord_theme.dart';
import 'still_cache.dart';

/// A wooden pyramid metronome, drawn in code.
///
/// Like the real thing, the brass weight slides up the arm for slow tempos
/// and down for fast ones, and its top edge points at the tempo on the scale
/// behind the arm.
class PendulumPainter extends CustomPainter {
  PendulumPainter({
    required this.bpm,
    required this.angle,
    required this.flash,
    required this.accent,
    this.cache,
    this.pixelRatio = 1,
    super.repaint,
  });

  /// Where to keep the case, scale and plinth between frames. Without one,
  /// everything is drawn every time.
  final StillCache? cache;
  final double pixelRatio;

  final double bpm;

  /// The arm's swing, -1 (far left) to 1 (far right).
  final double angle;

  /// 1 just after a click, fading to 0.
  final double flash;

  /// Whether the last click was an accent.
  final bool accent;

  static const maxSwing = 0.46; // radians, about 26 degrees
  static const _walnutLight = Color(0xFF6B4630);
  static const _walnut = Color(0xFF4A2F20);
  static const _walnutDark = Color(0xFF26170F);
  static const _bone = Color(0xFFEDE6D6);
  static const _brassLight = Color(0xFFF4DE9E);
  static const _brass = Color(0xFFC8A04E);
  static const _brassDark = Color(0xFF7A5A22);

  /// Where the weight sits for [bpm]: 0 at the pivot, 1 at the arm's tip.
  static double weightAt(num bpm) {
    final t =
        (math.log(bpm.clamp(Metronome.minBpm, Metronome.maxBpm) / Metronome.minBpm) /
                math.log(Metronome.maxBpm / Metronome.minBpm))
            .clamp(0.0, 1.0);
    return 0.86 - t * 0.62;
  }

  /// Whether the scale number for [mark] sits where the weight passes.
  bool underWeight(int mark, double h, Offset pivot, double armLen) {
    final y = pivot.dy - armLen * weightAt(mark);
    final wTop = pivot.dy - armLen * weightAt(bpm);
    return y > wTop - h * 0.02 && y < wTop + h * 0.085;
  }

  void _number(Canvas canvas, int m, double w, double cx, double y) {
    final tp = TextPainter(
      text: TextSpan(
        text: '$m',
        style: PcFonts.style(size: w * 0.036, color: _bone.withValues(alpha: 0.7), height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx + w * 0.035, y - tp.height / 2));
    tp.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final cx = w / 2;
    final pivot = Offset(cx, h * 0.8);
    final armLen = pivot.dy - h * 0.1;
    final c = cache;
    if (c == null) {
      _still(canvas, size, coverable: false);
    } else {
      // The case only changes with the tempo (the weight hides a different
      // number), so it is drawn once per tempo and reused.
      c.paint(
        canvas,
        size,
        pixelRatio,
        bpm,
        (canvas) => _still(canvas, size, coverable: false),
        pad: 24,
      );
    }
    // The number under the weight shows only while the arm swings clear.
    if (angle.abs() >= 0.25) _still(canvas, size, coverable: true, numbersOnly: true);
    _moving(canvas, size, pivot, armLen);
  }

  /// The case, the tempo scale and the plinth. With [coverable], only the
  /// scale number the weight passes over; otherwise every other part.
  void _still(Canvas canvas, Size size, {required bool coverable, bool numbersOnly = false}) {
    final w = size.width, h = size.height;
    if (numbersOnly) {
      final cx = w / 2;
      final pivot = Offset(cx, h * 0.8);
      final armLen = pivot.dy - h * 0.1;
      const marks = [40, 60, 80, 100, 120, 160, 208];
      for (final m in marks) {
        if (underWeight(m, h, pivot, armLen)) {
          _number(canvas, m, w, cx, pivot.dy - armLen * weightAt(m));
        }
      }
      return;
    }
    final cx = w / 2;
    final top = h * 0.04, bottom = h * 0.9;
    final topHalf = w * 0.13, bottomHalf = w * 0.4;

    // Shadow on the "table".
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, h * 0.97), width: w * 0.95, height: h * 0.06),
      Paint()
        ..color = const Color(0x88000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // The case.
    final body = Path()
      ..moveTo(cx - topHalf, top + 6)
      ..quadraticBezierTo(cx, top - 4, cx + topHalf, top + 6)
      ..lineTo(cx + bottomHalf, bottom)
      ..lineTo(cx - bottomHalf, bottom)
      ..close();
    final bodyRect = Rect.fromLTRB(cx - bottomHalf, top, cx + bottomHalf, bottom);
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          bodyRect.topLeft,
          bodyRect.bottomRight,
          const [_walnutLight, _walnut, _walnutDark],
          const [0, 0.45, 1],
        ),
    );
    // Walnut grain, following the slope of the sides.
    canvas.save();
    canvas.clipPath(body);
    final grain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (var i = 0; i < 26; i++) {
      final f = i / 25 * 2 - 1;
      final x0 = cx + f * topHalf, x1 = cx + f * bottomHalf;
      final wob = math.sin(i * 2.3) * 3;
      grain.color = Color.fromRGBO(18, 10, 6, 0.18 + (i % 3) * 0.06);
      canvas.drawPath(
        Path()
          ..moveTo(x0, top)
          ..cubicTo(
            x0 + wob,
            top + (bottom - top) * 0.35,
            x1 - wob,
            top + (bottom - top) * 0.7,
            x1,
            bottom,
          ),
        grain,
      );
    }
    // Lit edge on the left, shade on the right.
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(cx - bottomHalf, 0),
          Offset(cx + bottomHalf, 0),
          const [Color(0x22FFFFFF), Color(0x00FFFFFF), Color(0x00000000), Color(0x44000000)],
          const [0, 0.25, 0.7, 1],
        ),
    );
    canvas.restore();
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x30FFE9D0),
    );

    // The recess behind the arm, with the tempo scale.
    final pivot = Offset(cx, h * 0.8);
    final armLen = pivot.dy - h * 0.1;
    final slotTop = h * 0.11, slotBottom = h * 0.84;
    final slot = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - w * 0.11, slotTop, cx + w * 0.11, slotBottom),
      Radius.circular(w * 0.05),
    );
    canvas.drawRRect(
      slot,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, slotTop), Offset(0, slotBottom), const [
          Color(0xFF0F0B09),
          Color(0xFF1C130E),
        ]),
    );
    canvas.drawRRect(
      slot,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x66000000),
    );
    // Scale: a tick for each classic marking, numbers on the right.
    const marks = [40, 60, 80, 100, 120, 160, 208];
    for (final m in [for (var b = 40; b <= 208; b += 8) b]) {
      final y = pivot.dy - armLen * weightAt(m);
      final major = marks.contains(m);
      canvas.drawLine(
        Offset(cx - w * (major ? 0.075 : 0.05), y),
        Offset(cx - w * 0.03, y),
        Paint()
          ..strokeWidth = major ? 1.1 : 0.7
          ..color = _bone.withValues(alpha: major ? 0.75 : 0.35),
      );
      // The weight covers the numbers it passes, so the one under it is left
      // to the moving layer, which hides it while the weight is over it.
      if (major && (underWeight(m, h, pivot, armLen) == coverable)) {
        _number(canvas, m, w, cx, y);
      }
    }

    // Brass plinth.
    final plinth = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - bottomHalf - 6, bottom - 2, cx + bottomHalf + 6, h * 0.95),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      plinth,
      Paint()
        ..shader = ui.Gradient.linear(
          plinth.outerRect.topCenter,
          plinth.outerRect.bottomCenter,
          const [Color(0xFF3A271B), Color(0xFF1A110C)],
        ),
    );
    canvas.drawLine(
      Offset(cx - bottomHalf - 4, bottom - 1),
      Offset(cx + bottomHalf + 4, bottom - 1),
      Paint()
        ..strokeWidth = 1.2
        ..color = _brass.withValues(alpha: 0.55),
    );
  }

  void _moving(Canvas canvas, Size size, Offset pivot, double armLen) {
    final w = size.width, h = size.height;
    // The arm.
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(angle * maxSwing);
    final rodW = math.max(2.2, w * 0.011);
    final rod = Rect.fromLTRB(-rodW / 2, -armLen, rodW / 2, h * 0.02);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rod, Radius.circular(rodW)),
      Paint()
        ..shader = ui.Gradient.linear(
          rod.centerLeft,
          rod.centerRight,
          const [Color(0xFF8A8F99), Color(0xFFF1F3F7), Color(0xFF6B707A)],
          const [0, 0.45, 1],
        ),
    );
    // The weight: a small brass trapezoid, glowing on the click.
    final wy = -armLen * weightAt(bpm);
    final ww = w * 0.085, wh = h * 0.07;
    final weight = Path()
      ..moveTo(-ww * 0.62, wy)
      ..lineTo(ww * 0.62, wy)
      ..lineTo(ww, wy + wh)
      ..lineTo(-ww, wy + wh)
      ..close();
    if (flash > 0.01) {
      canvas.drawCircle(
        Offset(0, wy + wh / 2),
        ww * (accent ? 2.6 : 2),
        Paint()
          ..shader = ui.Gradient.radial(Offset(0, wy + wh / 2), ww * (accent ? 2.6 : 2), [
            Pc.accent.withValues(alpha: 0.5 * flash),
            Pc.blue.withValues(alpha: 0.0),
          ]),
      );
    }
    canvas.drawPath(
      weight,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-ww, 0),
          Offset(ww, 0),
          const [_brassDark, _brassLight, _brass, _brassDark],
          const [0, 0.35, 0.6, 1],
        ),
    );
    canvas.drawLine(
      Offset(-ww * 0.62, wy),
      Offset(ww * 0.62, wy),
      Paint()
        ..strokeWidth = 1.2
        ..color = const Color(0xFFFFF3CC),
    );
    canvas.restore();

    // Pivot screw.
    canvas.drawCircle(
      pivot,
      w * 0.022,
      Paint()
        ..shader = ui.Gradient.radial(pivot.translate(-1.5, -1.5), w * 0.03, const [
          _brassLight,
          _brassDark,
        ]),
    );
  }

  @override
  bool shouldRepaint(PendulumPainter old) =>
      old.bpm != bpm || old.angle != angle || old.flash != flash || old.accent != accent;
}

/// Small music-note pictures for the subdivision picker: a quarter note,
/// two beamed eighths, a triplet and four sixteenths.
class NoteGlyphPainter extends CustomPainter {
  NoteGlyphPainter(this.count, this.color);

  final int count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final h = size.height;
    final n = count;
    final gap = n == 1 ? 0.0 : (size.width - 10) / (n - 1);
    final x0 = n == 1 ? size.width / 2 - 2 : 4.0;
    final headY = h * 0.78, stemTop = h * 0.18;
    for (var i = 0; i < n; i++) {
      final x = x0 + gap * i;
      canvas.save();
      canvas.translate(x, headY);
      canvas.rotate(-0.38);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 7, height: 5), p);
      canvas.restore();
      canvas.drawLine(Offset(x + 3.1, headY - 1), Offset(x + 3.1, stemTop), stroke);
    }
    if (n > 1) {
      final beam = Paint()
        ..color = color
        ..strokeWidth = 2.6;
      final xa = x0 + 3.1, xb = x0 + gap * (n - 1) + 3.1;
      canvas.drawLine(Offset(xa, stemTop + 1), Offset(xb, stemTop + 1), beam);
      if (n == 4) canvas.drawLine(Offset(xa, stemTop + 5), Offset(xb, stemTop + 5), beam);
      if (n == 3) {
        final tp = TextPainter(
          text: TextSpan(
            text: '3',
            style: PcFonts.style(size: 9, color: color, height: 1),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset((xa + xb) / 2 - tp.width / 2, stemTop - 11));
      }
    }
  }

  @override
  bool shouldRepaint(NoteGlyphPainter old) => old.count != count || old.color != color;
}
