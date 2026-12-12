import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/parchord_theme.dart';
import 'ambient.dart';
import 'soft_glow.dart';

/// parchord's night scene: a forest of guitar headstocks under a vinyl moon,
/// with six strings strung across the sky like wires.
///
/// [energy] makes the strings shimmer (0 still, 1 ringing) and [glow] lights
/// them lavender when a string is in tune. [full] adds the moon, the stars,
/// the amp and the mic stand; the tuner uses the quieter version.
class NightScene extends StatefulWidget {
  const NightScene({super.key, this.energy = 0, this.glow = 0, this.full = true});

  final double energy;
  final double glow;
  final bool full;

  @override
  State<NightScene> createState() => _NightSceneState();
}

class _NightSceneState extends State<NightScene> with SingleTickerProviderStateMixin {
  // A ringing string shimmers fast, so it gets every frame. Everything else
  // in the scene drifts slowly and runs on the 30-per-second ambient clock.
  late final Ticker _ticker = createTicker(_tick);
  final _ambient = AmbientClock();
  final _time = ValueNotifier<double>(0);
  final _cache = SceneCache();
  double _offset = 0;
  bool _canRun = true;

  void _tick(Duration elapsed) => _time.value = _offset + elapsed.inMicroseconds / 1e6;

  void _follow() => _time.value = _ambient.seconds.value;

  @override
  void initState() {
    super.initState();
    _ambient.seconds.addListener(_follow);
  }

  /// Only tick while something on screen moves: the full scene always has
  /// twinkling stars and drifting notes, but the tuner's quiet strip is a
  /// still picture until a string rings.
  void _syncClocks() {
    final ringing = _canRun && widget.energy > 0;
    final drifting = _canRun && widget.full && !ringing;
    if (ringing && !_ticker.isActive) {
      _offset = _time.value;
      _ticker.start();
    } else if (!ringing && _ticker.isActive) {
      _ticker.stop();
    }
    if (drifting && !_ambient.isRunning) {
      _ambient.seconds.value = _time.value;
    }
    _ambient.run(drifting);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _canRun = AmbientClock.shouldRun(context);
    _syncClocks();
  }

  @override
  void didUpdateWidget(NightScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncClocks();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ambient.dispose();
    _time.dispose();
    _cache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: ScenePainter(
            time: _time,
            energy: widget.energy,
            glow: widget.glow,
            full: widget.full,
            cache: _cache,
            pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// The parts of the scene that never move, drawn once into three images at
/// the screen's pixel density: the sky, the back row and the front row.
///
/// The web build redraws the whole screen every frame, so painting the
/// hills, headstocks and gradients afresh 60 times a second was most of the
/// lag. Now a frame is three image copies plus the few things that move.
class SceneCache {
  Size? _size;
  double _ratio = 0;
  bool _full = true;
  ui.Image? sky;
  ui.Image? back;
  ui.Image? front;
  List<SceneStar> stars = const [];

  bool matches(Size size, double ratio, bool full) =>
      sky != null && _size == size && _ratio == ratio && _full == full;

  /// How far down the back and front row images start.
  double rowTop = 0;

  void store(Size size, double ratio, bool full, ui.Image s, ui.Image b, ui.Image f, double top) {
    dispose();
    rowTop = top;
    _size = size;
    _ratio = ratio;
    _full = full;
    sky = s;
    back = b;
    front = f;
  }

  void dispose() {
    sky?.dispose();
    back?.dispose();
    front?.dispose();
    sky = back = front = null;
  }
}

/// One star in the sky, placed once per size.
class SceneStar {
  const SceneStar(this.at, this.r, this.phase, this.speed, this.lavender, this.fade);
  final Offset at;
  final double r;
  final double phase;
  final double speed;
  final bool lavender;
  final double fade;
}

class ScenePainter extends CustomPainter {
  ScenePainter({
    required this.time,
    this.energy = 0,
    this.glow = 0,
    this.full = true,
    SceneCache? cache,
    this.pixelRatio = 1,
  }) : cache = cache ?? SceneCache(),
       super(repaint: time);

  final ValueListenable<double> time;
  final double energy;
  final double glow;
  final bool full;
  final SceneCache cache;
  final double pixelRatio;

  static const _hillFar = Color(0xFF23263D);
  static const _hillFarLow = Color(0xFF1D1F31);
  static const _treeBack = Color(0xFF1E2033);
  static const _hillMid = Color(0xFF181925);
  static const _treeFront = Color(0xFF121319);
  static const _rim = Color(0x47C3CAFF);
  static const _rimBack = Color(0x1FC3CAFF);

  /// The page fades in at the top and out at the bottom, as the old
  /// ShaderMask did: 0 at the top edge, 1 from 16% down to 90%, 0 at the
  /// bottom.
  static double fadeAt(double y, double h) {
    final f = y / h;
    if (f < 0.16) return (f / 0.16).clamp(0.0, 1.0);
    if (f > 0.9) return ((1 - f) / 0.1).clamp(0.0, 1.0);
    return 1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final t = time.value;
    if (!cache.matches(size, pixelRatio, full)) _bake(size);

    final image = Paint()..filterQuality = FilterQuality.none;
    void blit(ui.Image? img, [double top = 0]) {
      if (img == null) return;
      canvas.save();
      canvas.translate(0, top);
      canvas.scale(1 / pixelRatio);
      canvas.drawImage(img, Offset.zero, image);
      canvas.restore();
    }

    blit(cache.sky);
    if (full) {
      _stars(canvas, t);
      final c = moonCenter(size);
      _moonSheen(canvas, c, moonRadius(size), t, fadeAt(c.dy, h));
    }
    blit(cache.back, cache.rowTop);
    _strings(canvas, w, h, t);
    blit(cache.front, cache.rowTop);
    if (full) _propsMoving(canvas, w, h, t);
  }

  static Offset moonCenter(Size s) => Offset(s.width * 0.8, s.height * 0.2);
  static double moonRadius(Size s) =>
      (math.min(s.width, s.height) * 0.085).clamp(18, 44).toDouble();

  /// Draws the still parts into the cache, once per size.
  void _bake(Size size) {
    final w = size.width;
    final h = size.height;
    final pw = (w * pixelRatio).ceil();
    final ph = (h * pixelRatio).ceil();
    // [top] crops off empty sky above a row, so less is copied each frame.
    ui.Image record(void Function(Canvas c) draw, {double top = 0}) {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.scale(pixelRatio);
      c.translate(0, -top);
      final rect = Offset.zero & size;
      c.saveLayer(rect, Paint());
      draw(c);
      // Bake the top and bottom fade in, so no mask layer is needed per frame.
      c.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
            stops: [0, 0.16, 0.9, 1],
          ).createShader(rect),
      );
      c.restore();
      final pic = rec.endRecording();
      final img = pic.toImageSync(pw, math.max(1, ph - (top * pixelRatio).floor()));
      pic.dispose();
      return img;
    }

    final sky = record((canvas) {
      // Blue haze rising off the horizon.
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, 0.55),
            radius: 0.9,
            colors: [Pc.blue.withValues(alpha: 0.26), Pc.blue.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
      if (full) _vinylMoon(canvas, moonCenter(size), moonRadius(size));
    });
    // The tallest headstocks reach 24% down from the top; nothing is above.
    final rowTop = (h * 0.2).floorToDouble();
    final back = record((canvas) => _backRow(canvas, w, h), top: rowTop);
    final front = record((canvas) => _frontRow(canvas, w, h), top: rowTop);
    cache.store(size, pixelRatio, full, sky, back, front, rowTop);

    // Stars, placed once. Any that would sit on the moon are left out, since
    // the moon is drawn underneath them now.
    final rng = math.Random(7);
    final moon = moonCenter(size);
    final moonR = moonRadius(size);
    final stars = <SceneStar>[];
    for (var i = 0; i < 46; i++) {
      final x = rng.nextDouble() * w;
      final y = rng.nextDouble() * h * 0.56;
      final r = 0.5 + rng.nextDouble() * 1.1;
      final phase = rng.nextDouble() * math.pi * 2;
      final speed = 0.5 + rng.nextDouble();
      final at = Offset(x, y);
      if (full && (at - moon).distance < moonR * 1.15) continue;
      stars.add(SceneStar(at, r, phase, speed, i % 7 == 0, fadeAt(y, h)));
    }
    cache.stars = stars;
  }

  void _backRow(Canvas canvas, double w, double h) {
    // Far hills, their ridge a slow sound wave.
    _hill(
      canvas,
      w,
      h,
      (x) {
        final u = x / w * 2 * math.pi;
        return h * 0.64 + h * 0.035 * math.sin(u * 1.3 + 0.7) + h * 0.018 * math.sin(u * 3.1);
      },
      const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_hillFar, _hillFarLow],
      ),
    );

    // Back row of headstocks.
    const back = [
      (0.03, 0.34),
      (0.15, 0.5),
      (0.27, 0.29),
      (0.4, 0.4),
      (0.53, 0.27),
      (0.64, 0.36),
      (0.77, 0.52),
      (0.93, 0.33),
    ];
    for (var i = 0; i < back.length; i++) {
      final (fx, fh) = back[i];
      _headstock(
        canvas,
        Offset(w * fx, h * 0.76),
        h * fh,
        _treeBack,
        _rimBack,
        tilt: (i.isEven ? 1 : -1) * 0.03,
      );
    }
  }

  void _frontRow(Canvas canvas, double w, double h) {
    // Middle ground.
    _hill(canvas, w, h, (x) {
      final u = x / w * 2 * math.pi;
      return h * 0.8 + h * 0.02 * math.sin(u * 0.9 + 2.2);
    }, const LinearGradient(colors: [_hillMid, _hillMid]));

    // Front row, leaving the middle clear for Hum.
    const front = [(0.02, 0.48), (0.12, 0.66), (0.22, 0.4), (0.8, 0.6), (0.91, 0.44), (1.0, 0.56)];
    for (var i = 0; i < front.length; i++) {
      final (fx, fh) = front[i];
      _headstock(
        canvas,
        Offset(w * fx, h * 0.9),
        h * fh,
        _treeFront,
        _rim,
        tilt: (i.isEven ? -1 : 1) * 0.025,
      );
    }

    if (full) _propsStill(canvas, w, h);

    // Front ground, fading into the page.
    final ground = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w; x += w / 24) {
      final u = x / w * 2 * math.pi;
      ground.lineTo(x, h * 0.9 + h * 0.012 * math.sin(u * 1.4 + 0.4));
    }
    ground
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      ground,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFF15161D), Pc.background],
        ).createShader(Rect.fromLTWH(0, h * 0.88, w, h * 0.12)),
    );
  }

  void _stars(Canvas canvas, double t) {
    final paint = Paint();
    for (final st in cache.stars) {
      final a = (0.18 + 0.5 * (0.5 + 0.5 * math.sin(t * st.speed + st.phase))) * st.fade;
      if (a < 0.01) continue;
      paint.color = (st.lavender ? Pc.accent : Pc.text).withValues(alpha: a);
      canvas.drawCircle(st.at, st.r, paint);
    }
  }

  /// The moon is a record, turning slowly.
  void _vinylMoon(Canvas canvas, Offset c, double r) {
    canvas.drawCircle(
      c,
      r * 2.6,
      Paint()
        ..shader = RadialGradient(
          colors: [Pc.accent.withValues(alpha: 0.13), Pc.accent.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: r * 2.6)),
    );
    final disc = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3A3D60), Color(0xFF1B1D2C)],
        ).createShader(disc),
    );
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = const Color(0x14F3F3F1);
    for (var k = 0; k < 7; k++) {
      canvas.drawCircle(c, r * (0.44 + k * 0.075), groove);
    }
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Pc.accent.withValues(alpha: 0.35),
    );
    canvas.drawCircle(c, r * 0.33, Paint()..color = Pc.accent.withValues(alpha: 0.92));
    canvas.drawCircle(c, r * 0.2, Paint()..color = const Color(0xFFA9B2FF));
    canvas.drawCircle(c, r * 0.05, Paint()..color = Pc.background);
  }

  /// Light catching the grooves, turning with the record. Drawn over the
  /// moon, so it repeats the label on top.
  void _moonSheen(Canvas canvas, Offset c, double r, double t, double fade) {
    final disc = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r * 0.97,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, fade)
        ..shader = SweepGradient(
          transform: GradientRotation(t * 0.35),
          colors: const [
            Color(0x00FFFFFF),
            Color(0x1FFFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
            Color(0x14FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: const [0, 0.08, 0.18, 0.5, 0.58, 0.68],
        ).createShader(disc),
    );
    canvas.drawCircle(c, r * 0.33, Paint()..color = Pc.accent.withValues(alpha: 0.92 * fade));
    canvas.drawCircle(c, r * 0.2, Paint()..color = const Color(0xFFA9B2FF).withValues(alpha: fade));
    canvas.drawCircle(c, r * 0.05, Paint()..color = Pc.background.withValues(alpha: fade));
  }

  void _hill(Canvas canvas, double w, double h, double Function(double) ridge, Gradient fill) {
    final path = Path()..moveTo(0, h);
    final step = w / 32;
    for (var x = 0.0; x <= w + 0.1; x += step) {
      path.lineTo(x, ridge(x));
    }
    path
      ..lineTo(w, h)
      ..close();
    final top = ridge(0) - h * 0.06;
    canvas.drawPath(path, Paint()..shader = fill.createShader(Rect.fromLTWH(0, top, w, h - top)));
  }

  /// One headstock "tree": a neck rising from the ground and a 3+3 headstock
  /// whose tuning keys stick out like branches.
  void _headstock(
    Canvas canvas,
    Offset base,
    double height,
    Color color,
    Color rim, {
    double tilt = 0,
  }) {
    final head = height * 0.4;
    final headW = height * 0.15;
    final neckTop = height - head;
    final neckW = math.max(2.5, height * 0.038);

    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(tilt);

    final path = Path()
      // Neck, a little wider at the bottom.
      ..moveTo(-neckW * 0.65, 0)
      ..lineTo(-neckW / 2, -neckTop)
      // Headstock, flaring out then rounding over the top.
      ..cubicTo(
        -headW * 0.5,
        -neckTop - head * 0.18,
        -headW * 0.56,
        -neckTop - head * 0.55,
        -headW * 0.44,
        -neckTop - head * 0.9,
      )
      ..quadraticBezierTo(-headW * 0.2, -height * 1.015, headW * 0.12, -height)
      ..quadraticBezierTo(headW * 0.48, -height * 0.985, headW * 0.46, -neckTop - head * 0.82)
      ..cubicTo(
        headW * 0.54,
        -neckTop - head * 0.5,
        headW * 0.48,
        -neckTop - head * 0.16,
        neckW / 2,
        -neckTop,
      )
      ..lineTo(neckW * 0.65, 0)
      ..close();

    final fill = Paint()..color = color;
    // Tuning keys: three a side.
    final keyLen = headW * 0.42;
    final keyH = math.max(1.6, headW * 0.1);
    for (var k = 0; k < 3; k++) {
      final y = -neckTop - head * (0.3 + k * 0.22);
      for (final side in const [-1.0, 1.0]) {
        final edge = side * headW * 0.47;
        final shaft = Rect.fromLTWH(side < 0 ? edge - keyLen : edge, y - keyH / 2, keyLen, keyH);
        canvas.drawRRect(RRect.fromRectAndRadius(shaft, Radius.circular(keyH)), fill);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(edge + side * keyLen, y),
            width: keyH * 2.6,
            height: keyH * 4,
          ),
          fill,
        );
      }
    }
    canvas.drawPath(path, fill);

    // Rim light on the left, from the moon.
    final bounds = path.getBounds();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          colors: [rim, rim.withValues(alpha: 0)],
          stops: const [0, 0.45],
        ).createShader(bounds),
    );
    canvas.restore();
  }

  void _strings(Canvas canvas, double w, double h, double t) {
    // The in-tune glow is two wide, faint strokes rather than a blur, which
    // is much cheaper to draw every frame on the web.
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 6; i++) {
      final y0 = h * (0.27 + i * 0.02);
      final y1 = h * (0.23 + i * 0.024);
      final sag = h * 0.035;
      final amp = energy * (2.4 - i * 0.25);
      final path = Path();
      for (var s = 0; s <= 48; s++) {
        final f = s / 48;
        final x = f * w;
        final envelope = math.sin(math.pi * f);
        final ring = amp == 0 ? 0.0 : amp * envelope * math.sin(t * 38 + i * 1.7 + f * 9);
        final y = y0 + (y1 - y0) * f + sag * envelope + ring;
        if (s == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      final width = 1.25 - i * 0.1;
      if (glow > 0.01) {
        glowPaint
          ..strokeWidth = width + 7
          ..color = Pc.accent.withValues(alpha: 0.12 * glow);
        canvas.drawPath(path, glowPaint);
        glowPaint
          ..strokeWidth = width + 3
          ..color = Pc.accent.withValues(alpha: 0.26 * glow);
        canvas.drawPath(path, glowPaint);
      }
      paint
        ..strokeWidth = width
        ..color = Color.lerp(
          Pc.accent.withValues(alpha: 0.2 + 0.12 * energy),
          Pc.accent.withValues(alpha: 0.9),
          glow,
        )!;
      canvas.drawPath(path, paint);
    }
  }

  /// A small amp and a mic stand on the hill, joined by a cable.
  void _propsStill(Canvas canvas, double w, double h) {
    final unit = math.min(w, h * 1.1) / 390;
    final ground = h * 0.9;

    // Amp.
    final ampW = 58 * unit;
    final ampH = 44 * unit;
    final ampX = w * 0.31;
    final amp = Rect.fromLTWH(ampX - ampW / 2, ground - ampH + 2 * unit, ampW, ampH);
    final body = Paint()..color = const Color(0xFF101117);
    canvas.drawRRect(RRect.fromRectAndRadius(amp, Radius.circular(5 * unit)), body);
    canvas.drawRRect(
      RRect.fromRectAndRadius(amp, Radius.circular(5 * unit)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = const LinearGradient(
          colors: [_rim, Color(0x00C3CAFF)],
          stops: [0, 0.6],
        ).createShader(amp),
    );
    // Handle.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(amp.center.dx, amp.top - 2 * unit),
          width: 18 * unit,
          height: 4 * unit,
        ),
        Radius.circular(2 * unit),
      ),
      body,
    );
    // Speaker cone.
    final cone = Offset(amp.center.dx, amp.center.dy + 3 * unit);
    final coneR = ampH * 0.32;
    canvas.drawCircle(cone, coneR, Paint()..color = const Color(0xFF1B1D2A));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0x22F3F3F1);
    canvas.drawCircle(cone, coneR, ring);
    canvas.drawCircle(cone, coneR * 0.62, ring);
    canvas.drawCircle(cone, coneR * 0.22, Paint()..color = const Color(0xFF262A40));
    // Mic stand.
    final standX = w * 0.7;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF14151C);
    final top = Offset(standX, ground - 64 * unit);
    canvas.drawLine(Offset(standX, ground), top, stroke..strokeWidth = 2.4 * unit);
    canvas.drawLine(
      Offset(standX - 10 * unit, ground + 1),
      Offset(standX + 10 * unit, ground + 1),
      stroke,
    );
    final boomEnd = top + Offset(-20 * unit, -10 * unit);
    canvas.drawLine(top, boomEnd, stroke..strokeWidth = 2 * unit);
    canvas.save();
    canvas.translate(boomEnd.dx, boomEnd.dy);
    canvas.rotate(-0.45);
    final mic = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(-5 * unit, 0), width: 14 * unit, height: 7 * unit),
      Radius.circular(3.5 * unit),
    );
    canvas.drawRRect(mic, Paint()..color = const Color(0xFF181A24));
    canvas.drawRRect(
      mic,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = _rim,
    );
    canvas.restore();

    // Cable from the amp to the stand.
    final cable = Path()
      ..moveTo(amp.right - 4 * unit, ground)
      ..cubicTo(
        w * 0.44,
        ground + 16 * unit,
        w * 0.58,
        ground - 2 * unit,
        standX - 2 * unit,
        ground + 1,
      );
    canvas.drawPath(
      cable,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 * unit
        ..color = const Color(0xFF2A2D46),
    );
  }

  /// Where the amp sits, shared by the still and moving parts.
  static Rect ampRect(double w, double h) {
    final unit = math.min(w, h * 1.1) / 390;
    final ground = h * 0.9;
    final ampW = 58 * unit;
    final ampH = 44 * unit;
    final ampX = w * 0.31;
    return Rect.fromLTWH(ampX - ampW / 2, ground - ampH + 2 * unit, ampW, ampH);
  }

  /// The amp's breathing power light and the notes drifting up from it.
  void _propsMoving(Canvas canvas, double w, double h, double t) {
    final unit = math.min(w, h * 1.1) / 390;
    final amp = ampRect(w, h);
    final led = Offset(amp.right - 7 * unit, amp.top + 6 * unit);
    final pulse = 0.55 + 0.45 * (0.5 + 0.5 * math.sin(t * 1.6));
    // A soft radial spot in place of a blurred circle: it looks the same and
    // costs a fraction to draw.
    paintSoftGlow(canvas, led, 5 * unit, 3, Pc.blue.withValues(alpha: 0.5 * pulse));
    canvas.drawCircle(led, 1.6 * unit, Paint()..color = const Color(0xFF8E97FF));

    // Notes drifting up from the amp.
    for (var k = 0; k < 3; k++) {
      final p = (t * 0.07 + k / 3) % 1.0;
      final a = math.sin(math.pi * p) * 0.55;
      final x = amp.center.dx + math.sin(p * 5 + k * 2) * 12 * unit + (k - 1) * 8 * unit;
      final y = amp.top - 8 * unit - p * h * 0.32;
      _note(canvas, Offset(x, y), 5 * unit, Pc.accent.withValues(alpha: a));
    }
  }

  void _note(Canvas canvas, Offset at, double s, Color color) {
    final paint = Paint()..color = color;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.save();
    canvas.rotate(-0.4);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: s * 1.5, height: s), paint);
    canvas.restore();
    final stem = Paint()
      ..color = color
      ..strokeWidth = s * 0.22
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(s * 0.68, -s * 0.1), Offset(s * 0.68, -s * 2.6), stem);
    canvas.drawPath(
      Path()
        ..moveTo(s * 0.68, -s * 2.6)
        ..quadraticBezierTo(s * 1.5, -s * 2.0, s * 1.35, -s * 1.15),
      stem..style = PaintingStyle.stroke,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(ScenePainter old) =>
      old.energy != energy || old.glow != glow || old.full != full || old.time != time;
}
