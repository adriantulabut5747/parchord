import 'package:material_ui/material_ui.dart';

/// The parchord mark: a guitar pick in blue glass.
///
/// A 2D stand-in for the Blender render in the plan.
class PickMark extends StatelessWidget {
  const PickMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: const PickMarkPainter()),
      ),
    );
  }
}

class PickMarkPainter extends CustomPainter {
  const PickMarkPainter();

  static Path _pick() => Path()
    ..moveTo(50, 6)
    ..cubicTo(77, 6, 95, 17, 95, 37)
    ..cubicTo(95, 62, 71, 86, 50, 95)
    ..cubicTo(29, 86, 5, 62, 5, 37)
    ..cubicTo(5, 17, 23, 6, 50, 6)
    ..close();

  static Path _fold() => Path()
    ..moveTo(50, 6)
    ..cubicTo(66, 6, 79, 10, 87, 18)
    ..cubicTo(70, 26, 58, 44, 50, 95)
    ..cubicTo(29, 86, 5, 62, 5, 37)
    ..cubicTo(5, 17, 23, 6, 50, 6)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    const box = Rect.fromLTWH(0, 0, 100, 100);
    final pick = _pick();

    canvas.drawPath(
      pick,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-0.7, -0.9),
          end: Alignment(0.7, 1),
          colors: [Color(0xFF8E97FF), Color(0xFF3446F0), Color(0xFF1F27A8)],
          stops: [0, 0.45, 1],
        ).createShader(box),
    );
    canvas.drawPath(
      _fold(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x8CC3CAFF), Color(0x149B8CFF)],
        ).createShader(box),
    );
    canvas.drawPath(
      pick,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.36, -0.56),
          radius: 0.5,
          colors: [Color(0xD9FFFFFF), Color(0x00FFFFFF)],
        ).createShader(box),
    );
    canvas.drawPath(
      pick,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x99C3CAFF),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(PickMarkPainter oldDelegate) => false;
}
