import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Paints what a disc of radius [r] blurred by [sigma] looks like, as a
/// radial fade. A real blur is redrawn from scratch on every frame on the
/// web, and a handful of them is enough to drop frames; this is one gradient
/// fill and looks the same.
void paintSoftGlow(Canvas canvas, Offset c, double r, double sigma, Color color) {
  if (r > sigma * 2) {
    // A wide disc keeps a solid middle and only its edge goes soft, along
    // the same curve a blur gives it.
    final outer = r + sigma * 2.5;
    const edge = [(-2.0, 0.977), (-1.0, 0.841), (0.0, 0.5), (1.0, 0.159), (2.0, 0.023), (2.5, 0.0)];
    canvas.drawCircle(
      c,
      outer,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color,
            for (final (_, a) in edge) color.withValues(alpha: color.a * a),
          ],
          stops: [0, for (final (d, _) in edge) (r + d * sigma) / outer],
        ).createShader(Rect.fromCircle(center: c, radius: outer)),
    );
    return;
  }
  // A small disc blurs into a bell: the same light, spread wider and dimmer
  // in the middle.
  final spread = math.sqrt(sigma * sigma + r * r / 4);
  final peak = math.min(1.0, r * r / (2 * spread * spread));
  final outer = spread * 3;
  const steps = 6;
  canvas.drawCircle(
    c,
    outer,
    Paint()
      ..shader = RadialGradient(
        colors: [
          for (var i = 0; i <= steps; i++)
            color.withValues(alpha: color.a * peak * math.exp(-math.pow(3 * i / steps, 2) / 2)),
        ],
        stops: [for (var i = 0; i <= steps; i++) i / steps],
      ).createShader(Rect.fromCircle(center: c, radius: outer)),
  );
}
