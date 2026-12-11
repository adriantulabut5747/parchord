// Draws the launcher icons from the 2D pick mark.
//
// Run from app/:  flutter test tool/render_icons_test.dart
//
// Replace these with renders of the Blender glass pick when they exist.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parchord/widgets/mark.dart';

const _res = 'android/app/src/main/res';
const _densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};

Future<void> _write(String path, int px, void Function(Canvas c, double s) draw) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  draw(canvas, px.toDouble());
  final image = await recorder.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

void _pick(Canvas c, double size, double fraction) {
  final p = size * fraction;
  c.save();
  c.translate((size - p) / 2, (size - p) / 2 + p * 0.03);
  const PickMarkPainter().paint(c, Size(p, p));
  c.restore();
}

void main() {
  test('render launcher icons', () async {
    for (final e in _densities.entries) {
      final legacy = (48 * e.value).round();
      await _write('$_res/mipmap-${e.key}/ic_launcher.png', legacy, (c, s) {
        final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.06, s * 0.06, s * 0.88, s * 0.88),
          Radius.circular(s * 0.2),
        );
        c.drawRRect(r, Paint()..color = const Color(0xFF1C1D20));
        c.drawRRect(
          r,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(0, 1),
              radius: 1,
              colors: [Color(0x803446F0), Color(0x003446F0)],
            ).createShader(r.outerRect),
        );
        _pick(c, s, 0.56);
      });
      final adaptive = (108 * e.value).round();
      await _write(
        '$_res/mipmap-${e.key}/ic_launcher_foreground.png',
        adaptive,
        (c, s) => _pick(c, s, 0.42),
      );
    }
  });
}
