import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// A fine film grain over the whole app, so the flat dark fills read as
/// printed rather than flat digital colour. Drawn once; it never animates.
class Grain extends StatelessWidget {
  const Grain({super.key});

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(painter: _GrainPainter(), child: SizedBox.expand()),
        ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(3);
    final count = (size.width * size.height / 110).round().clamp(0, 20000) * 2;
    Float32List points() {
      final list = Float32List(count);
      for (var i = 0; i < count; i += 2) {
        list[i] = rng.nextDouble() * size.width;
        list[i + 1] = rng.nextDouble() * size.height;
      }
      return list;
    }

    final paint = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square;
    canvas.drawRawPoints(ui.PointMode.points, points(), paint..color = const Color(0x0EFFFFFF));
    canvas.drawRawPoints(ui.PointMode.points, points(), paint..color = const Color(0x14000000));
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) => false;
}
