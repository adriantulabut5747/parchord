import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// A fine film grain over the whole app, so the flat dark fills read as
/// printed rather than flat digital colour. It never animates.
///
/// The grain is drawn once into a small tile at the screen's pixel density
/// and repeated across the screen as an image pattern. The web build redraws
/// the whole screen every frame, and tens of thousands of separate dots each
/// frame were a large share of that work; one tiled fill costs far less.
class Grain extends StatelessWidget {
  const Grain({super.key});

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(painter: _GrainPainter(ratio), child: const SizedBox.expand()),
        ),
      ),
    );
  }
}

/// The tile, shared by every grain on screen and made once per pixel density.
abstract final class GrainTile {
  /// The tile's size in logical pixels. Big enough that the repeat can't be
  /// seen at this strength.
  static const extent = 256.0;

  static ui.Image? _image;
  static double _ratio = 0;

  static ui.Image of(double ratio) {
    final existing = _image;
    if (existing != null && _ratio == ratio) return existing;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(ratio);
    // Same density as before: one light and one dark speck per 110 square
    // pixels.
    final rng = math.Random(3);
    final count = (extent * extent / 110).round() * 2;
    Float32List points() {
      final list = Float32List(count);
      for (var i = 0; i < count; i += 2) {
        list[i] = rng.nextDouble() * extent;
        list[i + 1] = rng.nextDouble() * extent;
      }
      return list;
    }

    final paint = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square;
    canvas.drawRawPoints(ui.PointMode.points, points(), paint..color = const Color(0x0EFFFFFF));
    canvas.drawRawPoints(ui.PointMode.points, points(), paint..color = const Color(0x14000000));
    final pic = rec.endRecording();
    final px = (extent * ratio).round();
    final img = pic.toImageSync(px, px);
    pic.dispose();
    _image = img;
    _ratio = ratio;
    return img;
  }
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter(this.ratio);

  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final tile = GrainTile.of(ratio);
    // Copy the tile across the screen as plain image draws, pixel for pixel:
    // a handful of copies, cheap on the GPU and in the software renderer.
    final step = tile.width / ratio;
    final paint = Paint()..filterQuality = FilterQuality.none;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(1 / ratio);
    for (var y = 0.0; y < size.height; y += step) {
      for (var x = 0.0; x < size.width; x += step) {
        canvas.drawImage(
          tile,
          Offset((x * ratio).roundToDouble(), (y * ratio).roundToDouble()),
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) => oldDelegate.ratio != ratio;
}
