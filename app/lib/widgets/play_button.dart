import 'package:material_ui/material_ui.dart';

import '../theme/parchord_theme.dart';

/// The big glass play button, in the blue of the pick.
class GlassPlayButton extends StatelessWidget {
  const GlassPlayButton({
    super.key,
    required this.playing,
    required this.onTap,
    this.size = 88,
    this.playLabel = 'Start',
    this.stopLabel = 'Stop',
    this.record = false,
  });

  /// Red glass with a dot, for recording.
  final bool record;

  final bool playing;
  final VoidCallback onTap;
  final double size;
  final String playLabel;
  final String stopLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: playing ? stopLabel : playLabel,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.35, -0.45),
              radius: 1.05,
              colors: record
                  ? const [Color(0xFFFF9C8F), Color(0xFFE5483A), Color(0xFF8E1F1A)]
                  : const [Color(0xFF9AA2FF), Pc.blue, Color(0xFF1F27A8)],
              stops: const [0, 0.55, 1],
            ),
            boxShadow: [
              BoxShadow(
                color: record ? const Color(0x99E5483A) : const Color(0x993446F0),
                blurRadius: 36,
                offset: Offset(0, 14),
                spreadRadius: -6,
              ),
              const BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8)),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Specular highlight, like the glass pick.
              Positioned(
                top: size * 0.136,
                left: size * 0.227,
                child: Container(
                  width: size * 0.3,
                  height: size * 0.136,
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
                  size: Size.square(size * 0.32),
                  painter: _PlayGlyph(playing, record: record),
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
  _PlayGlyph(this.playing, {this.record = false});
  final bool playing;
  final bool record;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Pc.text;
    if (playing) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: size.center(Offset.zero),
            width: size.width * 0.72,
            height: size.height * 0.72,
          ),
          const Radius.circular(4),
        ),
        p,
      );
    } else if (record) {
      canvas.drawCircle(size.center(Offset.zero), size.width * 0.34, p);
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
  bool shouldRepaint(_PlayGlyph old) => old.playing != playing || old.record != record;
}
