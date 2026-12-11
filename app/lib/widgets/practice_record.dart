import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/parchord_theme.dart';

/// Today's practice as a record on a platter: the grooves turn while you
/// play, and a lavender ring around the edge fills toward the day's goal.
class PracticeRecordPainter extends CustomPainter {
  PracticeRecordPainter({
    required this.progress,
    required this.turn,
    required this.glow,
    super.repaint,
  });

  /// Today's time over the goal; past 1 the ring goes round again, brighter.
  final double progress;

  /// How far the record has turned, in turns.
  final double turn;

  /// 0 to 1, how lit the ring is (it breathes while a session runs).
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final ringR = outer - 8;
    final recR = outer - 22;

    // Track for the goal ring.
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0x1AF3F3F1),
    );
    // Goal ticks every five minutes would crowd it; four quarter marks read
    // like the dial of a stopwatch.
    for (var q = 0; q < 4; q++) {
      final a = -math.pi / 2 + q * math.pi / 2;
      canvas.drawLine(
        c + Offset(math.cos(a), math.sin(a)) * (ringR + 6),
        c + Offset(math.cos(a), math.sin(a)) * (ringR + 11),
        Paint()
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round
          ..color = Pc.muted.withValues(alpha: 0.6),
      );
    }

    // The record's shadow and body.
    canvas.drawCircle(
      c + const Offset(0, 14),
      recR,
      Paint()
        ..color = const Color(0xAA000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.drawCircle(
      c,
      recR,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          recR,
          const [Color(0xFF1A1B20), Color(0xFF0E0F12), Color(0xFF16171B)],
          const [0, 0.7, 1],
        ),
    );

    // Grooves, slightly uneven like a pressed record, turning with the
    // music: a faint highlight on each groove comes round as it spins.
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(turn * 2 * math.pi);
    final rng = math.Random(7);
    final labelR = recR * 0.38;
    for (var r = labelR + 6; r < recR - 4; r += 2.2 + rng.nextDouble() * 1.2) {
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.7
          ..color = Color.fromRGBO(255, 255, 255, 0.025 + rng.nextDouble() * 0.03),
      );
    }
    // The gaps between tracks.
    for (final f in const [0.56, 0.71, 0.86]) {
      canvas.drawCircle(
        Offset.zero,
        recR * f,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFF07080A),
      );
    }
    // The label: blue glass, with a small printed mark that shows it turning.
    canvas.drawCircle(
      Offset.zero,
      labelR,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-labelR * 0.3, -labelR * 0.35),
          labelR * 1.4,
          const [Color(0xFF9AA2FF), Pc.blue, Color(0xFF1F27A8)],
          const [0, 0.55, 1],
        ),
    );
    canvas.drawCircle(
      Offset.zero,
      labelR - 5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0x55FFFFFF),
    );
    final arc = Rect.fromCircle(center: Offset.zero, radius: labelR - 10);
    canvas.drawArc(
      arc,
      -math.pi * 0.85,
      math.pi * 0.3,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x99FFFFFF),
    );
    canvas.restore();

    // Light from above doesn't turn with the record.
    canvas.drawCircle(
      c,
      recR,
      Paint()
        ..shader = ui.Gradient.sweep(
          c,
          const [
            Color(0x00FFFFFF),
            Color(0x14FFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
            Color(0x10FFFFFF),
            Color(0x00FFFFFF),
          ],
          const [0, 0.1, 0.22, 0.5, 0.6, 0.72],
        ),
    );
    // Spindle hole.
    canvas.drawCircle(c, 4, Paint()..color = const Color(0xFF0B0B0E));
    canvas.drawCircle(
      c,
      4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x66E9E4D6),
    );

    // The goal ring.
    final p = progress.clamp(0.0, 2.0);
    if (p > 0) {
      final rect = Rect.fromCircle(center: c, radius: ringR);
      final first = math.min(p, 1.0);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.sweep(
          c,
          const [Pc.accent, Pc.violet, Pc.accent],
          const [0, 0.5, 1],
          TileMode.clamp,
          -math.pi / 2,
          3 * math.pi / 2,
        );
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * first,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..color = Pc.accent.withValues(alpha: 0.18 + 0.18 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * first, false, paint);
      if (p > 1) {
        // Past the goal: a second, white lap.
        canvas.drawArc(
          rect,
          -math.pi / 2,
          2 * math.pi * (p - 1),
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..color = Pc.text.withValues(alpha: 0.9),
        );
      }
      // A bright bead at the head of the ring.
      final a = -math.pi / 2 + 2 * math.pi * first;
      final head = c + Offset(math.cos(a), math.sin(a)) * ringR;
      canvas.drawCircle(head, 5.5, Paint()..color = Pc.text);
    }
  }

  @override
  bool shouldRepaint(PracticeRecordPainter old) =>
      old.progress != progress || old.turn != turn || old.glow != glow;
}
