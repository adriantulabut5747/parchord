import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Keeps the still part of an animated drawing as an image, so each frame
/// copies one picture instead of drawing every path, gradient and label
/// again.
///
/// The web build redraws the whole screen on every frame of an animation
/// (it has no cache of its own), so a swinging pendulum used to redraw its
/// whole wooden case 60 times a second.
class StillCache {
  Object? _key;
  Size? _size;
  double _ratio = 0;
  ui.Image? _image;

  /// The still layer for [key] at [size], made first if the key, size or
  /// pixel density changed since last time. [pad] leaves room around the box
  /// for soft shadows that spill past it.
  ui.Image image(
    Size size,
    double ratio,
    Object key,
    void Function(Canvas canvas) draw, {
    double pad = 0,
  }) {
    final image = _image;
    if (image != null && _key == key && _size == size && _ratio == ratio) return image;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)
      ..scale(ratio)
      ..translate(pad, pad);
    draw(c);
    final pic = rec.endRecording();
    final next = pic.toImageSync(
      math.max(1, ((size.width + pad * 2) * ratio).ceil()),
      math.max(1, ((size.height + pad * 2) * ratio).ceil()),
    );
    pic.dispose();
    _image?.dispose();
    _image = next;
    _key = key;
    _size = size;
    _ratio = ratio;
    return next;
  }

  /// Draws the still layer at the top left of the box, pixel for pixel.
  /// [opacity] fades the whole layer, for a glow that breathes.
  void paint(
    Canvas canvas,
    Size size,
    double ratio,
    Object key,
    void Function(Canvas canvas) draw, {
    double pad = 0,
    double opacity = 1,
  }) {
    if (size.isEmpty) return;
    final img = image(size, ratio, key, draw, pad: pad);
    canvas.save();
    canvas.translate(-pad, -pad);
    canvas.scale(1 / ratio);
    canvas.drawImage(
      img,
      Offset.zero,
      Paint()
        ..filterQuality = FilterQuality.none
        ..color = Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0)),
    );
    canvas.restore();
  }

  void dispose() {
    _image?.dispose();
    _image = null;
  }
}
