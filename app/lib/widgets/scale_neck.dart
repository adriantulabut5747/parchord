import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../chords/chord_theory.dart';
import '../theme/parchord_theme.dart';
import '../theory/scales.dart';
import 'chord_diagram.dart' show paintGlassDot;
import 'soft_glow.dart';
import 'still_cache.dart';

/// A note being played on the neck, and how bright its flash still is.
typedef NeckFlash = ({NeckSpot? spot, double glow});

/// The neck from the nut to the 15th fret, lying on its side the way you
/// look down at your own guitar: high E on top, frets getting closer
/// together up the neck. Every note of the scale is a dot; the box you
/// practise in is lit, the rest are dimmer.
class ScaleNeck extends StatefulWidget {
  const ScaleNeck({
    super.key,
    required this.scale,
    required this.root,
    this.degrees = false,
    this.flash,
    this.onTapSpot,
  });

  final Scale scale;
  final Root root;

  /// Show 1, ♭3, 5… on the dots instead of note names.
  final bool degrees;
  final ValueListenable<NeckFlash>? flash;
  final ValueChanged<NeckSpot>? onTapSpot;

  static const height = 252.0;

  @override
  State<ScaleNeck> createState() => _ScaleNeckState();
}

class _ScaleNeckState extends State<ScaleNeck> with SingleTickerProviderStateMixin {
  late final AnimationController _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    value: 1,
  );
  final _scroll = ScrollController();
  final _woodCache = StillCache();
  final _stringsCache = StillCache();
  final _dotsCache = StillCache();
  late _Dots _from = _Dots.of(widget.scale, widget.root);
  late _Dots _to = _from;
  double _width = 0;

  @override
  void didUpdateWidget(ScaleNeck old) {
    super.didUpdateWidget(old);
    if (old.scale != widget.scale || old.root != widget.root) {
      _from = _to;
      _to = _Dots.of(widget.scale, widget.root);
      _change.forward(from: 0);
      if (old.root.pc != widget.root.pc) _scrollToBox(animate: true);
    }
  }

  @override
  void dispose() {
    _change.dispose();
    _scroll.dispose();
    _woodCache.dispose();
    _stringsCache.dispose();
    _dotsCache.dispose();
    super.dispose();
  }

  void _scrollToBox({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || _width == 0) return;
      final geo = _NeckGeometry(Size(_width, ScaleNeck.height));
      final box = boxFrets(widget.root);
      final mid = (geo.fretX(box.from - 0.5) + geo.fretX(box.to.toDouble())) / 2;
      final target = (mid - _scroll.position.viewportDimension / 2).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      if (animate) {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  void _tap(Offset local) {
    final geo = _NeckGeometry(Size(_width, ScaleNeck.height));
    final spot = geo.spotAt(local);
    if (spot == null) return;
    if (widget.scale.intervalOf(widget.root, spot.midi % 12) == null) return;
    widget.onTapSpot?.call(spot);
  }

  @override
  Widget build(BuildContext context) {
    final box = boxFrets(widget.root);
    return Semantics(
      label:
          'Neck showing ${widget.root.name} ${widget.scale.name.toLowerCase()}, '
          'box at frets ${box.from} to ${box.to}',
      child: LayoutBuilder(
        builder: (context, c) {
          final width = math.max(c.maxWidth, 940.0);
          if (width != _width) {
            final first = _width == 0;
            _width = width;
            if (first) _scrollToBox(animate: false);
          }
          final listenables = <Listenable>[_change, ?widget.flash];
          return SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _tap(d.localPosition),
              // Its own layer, so scrolling the neck slides the picture
              // instead of painting it again.
              child: RepaintBoundary(
                child: CustomPaint(
                  size: Size(width, ScaleNeck.height),
                  painter: _ScaleNeckPainter(
                    change: _change,
                    from: _from,
                    to: _to,
                    degrees: widget.degrees,
                    flash: widget.flash,
                    repaint: Listenable.merge(listenables),
                    caches: (wood: _woodCache, strings: _stringsCache, dots: _dotsCache),
                    pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Every dot of one scale in one key, with its label, plus the box.
class _Dots {
  _Dots(this.scale, this.root, this.spots, this.box);

  factory _Dots.of(Scale scale, Root root) {
    final spots = <NeckSpot, ({String note, String degree, bool root})>{};
    for (var s = 0; s < 6; s++) {
      for (var f = 0; f <= neckFrets; f++) {
        final spot = NeckSpot(s, f);
        final i = scale.intervalOf(root, spot.midi % 12);
        if (i == null) continue;
        spots[spot] = (
          note: scale.nameOf(root, spot.midi % 12),
          degree: i.label,
          root: i.semitones == 0,
        );
      }
    }
    return _Dots(scale, root, spots, boxFrets(root));
  }

  final Scale scale;
  final Root root;
  final Map<NeckSpot, ({String note, String degree, bool root})> spots;
  final ({int from, int to}) box;
}

class _NeckGeometry {
  _NeckGeometry(this.size);

  final Size size;

  static const openW = 58.0;
  static const top = 30.0;
  static const bottom = 46.0;

  Rect get board => Rect.fromLTRB(openW, top, size.width - 14, size.height - bottom);

  double get stringGap => board.height / 6;

  /// Strings: high E (5) on top, low E (0) at the bottom.
  double stringY(int s) => board.top + stringGap * (5 - s + 0.5);

  /// The x of fret wire [n] (0 is the nut), spaced like a real neck: each
  /// fret is the twelfth root of two shorter than the one before.
  double fretX(double n) {
    if (n <= 0) return board.left + n * (board.left - 10);
    final full = 1 - math.pow(2, -neckFrets / 12);
    return board.left + board.width * (1 - math.pow(2, -n / 12)) / full;
  }

  /// Where a note's dot sits: halfway along its fret, or left of the nut
  /// for an open string.
  Offset dot(NeckSpot s) {
    final x = s.fret == 0
        ? board.left - openW / 2 + 2
        : (fretX(s.fret - 1.0) + fretX(s.fret.toDouble())) / 2;
    return Offset(x, stringY(s.string));
  }

  NeckSpot? spotAt(Offset p) {
    if (p.dy < board.top - 8 || p.dy > board.bottom + 8) return null;
    final s = (5 - ((p.dy - board.top) / stringGap).floor()).clamp(0, 5);
    if (p.dx < board.left) return NeckSpot(s, 0);
    for (var f = 1; f <= neckFrets; f++) {
      if (p.dx <= fretX(f.toDouble())) return NeckSpot(s, f);
    }
    return null;
  }
}

class _ScaleNeckPainter extends CustomPainter {
  _ScaleNeckPainter({
    required this.change,
    required this.from,
    required this.to,
    required this.degrees,
    required this.flash,
    required Listenable repaint,
    required this.caches,
    required this.pixelRatio,
  }) : super(repaint: repaint);

  /// The wood, the strings with the fret numbers, and the resting dots,
  /// kept between frames.
  final ({StillCache wood, StillCache strings, StillCache dots}) caches;
  final double pixelRatio;

  final Animation<double> change;
  final _Dots from;
  final _Dots to;
  final bool degrees;
  final ValueListenable<NeckFlash>? flash;

  static const _woodTop = Color(0xFF2A2125);
  static const _woodBottom = Color(0xFF1B1619);

  @override
  void paint(Canvas canvas, Size size) {
    final geo = _NeckGeometry(size);
    final board = geo.board;
    final t = Curves.easeOutCubic.transform(change.value);

    // The wood and the strings never move, so they are drawn once and
    // copied each frame (and while you scroll the neck) instead of redrawing
    // the grain, inlays and wires.
    caches.wood.paint(canvas, size, pixelRatio, 'wood', (canvas) => _wood(canvas, geo), pad: 40);

    // The box: a soft lavender wash over the frets you play the scale in.
    double lerp(double a, double b) => a + (b - a) * t;
    final boxL = lerp(geo.fretX(from.box.from - 1.0), geo.fretX(to.box.from - 1.0));
    final boxR = lerp(geo.fretX(from.box.to.toDouble()), geo.fretX(to.box.to.toDouble()));
    final boxRect = Rect.fromLTRB(
      math.max(boxL, board.left - geo.stringGap * 0.2) - (to.box.from == 0 ? 30 : 0) * t,
      board.top - 6,
      boxR,
      board.bottom + 6,
    );
    final boxRR = RRect.fromRectAndRadius(boxRect, const Radius.circular(14));
    canvas.drawRRect(
      boxRR,
      Paint()
        ..shader = ui.Gradient.linear(boxRect.topCenter, boxRect.bottomCenter, [
          Pc.accent.withValues(alpha: 0.10),
          Pc.violet.withValues(alpha: 0.05),
        ]),
    );
    canvas.drawRRect(
      boxRR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Pc.accent.withValues(alpha: 0.32),
    );

    caches.strings.paint(canvas, size, pixelRatio, 'strings', (canvas) {
      _strings(canvas, geo);
      // Fret numbers under the neck, where players look for them.
      for (final f in const [3, 5, 7, 9, 12, 15]) {
        _text(
          canvas,
          '$f',
          Offset((geo.fretX(f - 1.0) + geo.fretX(f.toDouble())) / 2, size.height - 22),
          PcFonts.style(size: 12, color: Pc.muted, letterSpacingEm: 0.02),
        );
      }
    }, pad: 8);

    // Dots. One that stays in both scales stays put; the rest fade.
    final r = math.min(13.5, geo.stringGap * 0.42);
    final f = flash?.value;
    if (change.value >= 1) {
      // Settled: every dot rests in place, so they are drawn once and
      // copied. Only the note being played is drawn each frame: its glow
      // under the dots, so its neighbours stay crisp, and the dot itself on
      // top.
      final spot = f?.spot;
      final info = spot == null ? null : to.spots[spot];
      final glow = f?.glow ?? 0;
      final playingHere = spot != null && info != null && glow > 0;
      final pr = r * (0.94 + 0.2 * glow);
      if (playingHere) _playGlow(canvas, geo.dot(spot), pr, info.root, glow);
      caches.dots.paint(canvas, size, pixelRatio, (to, degrees, r), (canvas) {
        for (final MapEntry(key: spot, value: info) in to.spots.entries) {
          final inBox = spot.fret >= to.box.from && spot.fret <= to.box.to;
          _dot(
            canvas,
            geo.dot(spot),
            r * 0.94,
            info,
            isRoot: info.root,
            alpha: inBox ? 1 : 0.42,
            playing: 0,
          );
        }
      }, pad: 24);
      if (playingHere) {
        final inBox = spot.fret >= to.box.from && spot.fret <= to.box.to;
        _dot(
          canvas,
          geo.dot(spot),
          pr,
          info,
          isRoot: info.root,
          alpha: inBox ? 1 : 0.42,
          playing: glow,
          withGlow: false,
        );
      }
      return;
    }
    final keys = {...from.spots.keys, ...to.spots.keys};
    for (final spot in keys) {
      final was = from.spots[spot];
      final now = to.spots[spot];
      final inBoxNow = spot.fret >= to.box.from && spot.fret <= to.box.to;
      final inBoxWas = spot.fret >= from.box.from && spot.fret <= from.box.to;
      final aNow = now == null ? 0.0 : (inBoxNow ? 1.0 : 0.42);
      final aWas = was == null ? 0.0 : (inBoxWas ? 1.0 : 0.42);
      final alpha = aWas + (aNow - aWas) * t;
      if (alpha <= 0.01) continue;
      final info = now ?? was!;
      final isRoot = (now != null && now.root) || (now == null && was!.root);
      final playing = f?.spot == spot ? f!.glow : 0.0;
      final popping = was == null ? Curves.easeOutBack.transform(change.value) : 1.0;
      final c = geo.dot(spot);
      final rr = r * (0.94 + 0.2 * playing) * popping;
      _dot(canvas, c, rr, info, isRoot: isRoot, alpha: alpha, playing: playing);
    }
  }

  void _wood(Canvas canvas, _NeckGeometry geo) {
    final board = geo.board;
    final rr = RRect.fromRectAndCorners(
      board,
      topRight: const Radius.circular(8),
      bottomRight: const Radius.circular(8),
    );
    canvas.drawRRect(
      rr.shift(const Offset(0, 12)),
      Paint()
        ..color = const Color(0x88000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = ui.Gradient.linear(
          board.topCenter,
          board.bottomCenter,
          const [_woodBottom, _woodTop, Color(0xFF2E2428), _woodTop, _woodBottom],
          const [0, 0.25, 0.5, 0.75, 1],
        ),
    );
    canvas.save();
    canvas.clipRRect(rr);
    // Grain runs along the neck.
    final rng = math.Random(23);
    for (var i = 0; i < 34; i++) {
      final y0 = board.top + rng.nextDouble() * board.height;
      final amp = 1 + rng.nextDouble() * 3;
      final freq = 0.004 + rng.nextDouble() * 0.01;
      final ph = rng.nextDouble() * 6;
      final path = Path();
      for (var x = board.left - 4; x <= board.right + 4; x += 8) {
        final y = y0 + math.sin(x * freq + ph) * amp;
        x == board.left - 4 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6 + rng.nextDouble()
          ..color = (rng.nextBool() ? const Color(0xFF000000) : const Color(0xFFFFE6D0)).withValues(
            alpha: 0.03 + rng.nextDouble() * 0.04,
          ),
      );
    }
    // Faint mother-of-pearl blocks, like the chord neck.
    for (var fret = 1; fret <= neckFrets; fret++) {
      final m = fret % 12;
      if (!(m == 0 || const {3, 5, 7, 9}.contains(m))) continue;
      final cx = (geo.fretX(fret - 1.0) + geo.fretX(fret.toDouble())) / 2;
      final w = (geo.fretX(fret.toDouble()) - geo.fretX(fret - 1.0)) * (m == 0 ? 0.42 : 0.3);
      final rect = Rect.fromCenter(
        center: Offset(cx, board.center.dy),
        width: w,
        height: board.height * (m == 0 ? 0.62 : 0.46),
      );
      final block = RRect.fromRectAndRadius(rect, const Radius.circular(2));
      canvas.drawRRect(
        block,
        Paint()
          ..shader = ui.Gradient.linear(
            rect.topLeft,
            rect.bottomRight,
            const [Color(0x1CF3E9FF), Color(0x16BFE8E4), Color(0x1EE9D2F0), Color(0x14C9D3FF)],
            const [0, 0.35, 0.7, 1],
          ),
      );
      canvas.drawRRect(
        block,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = const Color(0x14FFFFFF),
      );
    }
    // Nickel fret wires.
    for (var k = 1; k <= neckFrets; k++) {
      final x = geo.fretX(k.toDouble());
      final wire = Rect.fromLTRB(x - 1.4, board.top, x + 1.4, board.bottom);
      canvas.drawRect(wire.shift(const Offset(1.5, 0)), Paint()..color = const Color(0x55000000));
      canvas.drawRect(
        wire,
        Paint()
          ..shader = ui.Gradient.linear(
            wire.centerLeft,
            wire.centerRight,
            const [Color(0xFFE4E4E8), Color(0xFF8D8F99), Color(0xFF5B5D66)],
            const [0, 0.5, 1],
          ),
      );
    }
    canvas.restore();
    // The bone nut.
    final nut = Rect.fromLTRB(board.left - 7, board.top - 3, board.left, board.bottom + 3);
    canvas.drawRRect(
      RRect.fromRectAndRadius(nut, const Radius.circular(2)),
      Paint()
        ..shader = ui.Gradient.linear(
          nut.centerLeft,
          nut.centerRight,
          const [Color(0xFFBDB6A4), Color(0xFFE9E4D6), Color(0xFFF7F4EA)],
          const [0, 0.45, 1],
        ),
    );
  }

  void _strings(Canvas canvas, _NeckGeometry geo) {
    final board = geo.board;
    const gauges = [2.6, 2.2, 1.8, 1.4, 1.1, 0.9];
    for (var s = 0; s < 6; s++) {
      final y = geo.stringY(s);
      final g = gauges[s];
      final base = s < 3 ? const Color(0xFFC9B99A) : const Color(0xFFD9D9D6);
      final line = Rect.fromLTRB(board.left - 40, y - g / 2, board.right, y + g / 2);
      canvas.drawRect(line.shift(Offset(0, g + 1)), Paint()..color = const Color(0x66000000));
      canvas.drawRect(
        line,
        Paint()
          ..shader = ui.Gradient.linear(line.topCenter, line.bottomCenter, [
            base,
            Color.lerp(base, Colors.black, 0.45)!,
          ]),
      );
    }
  }

  void _dot(
    Canvas canvas,
    Offset c,
    double r,
    ({String note, String degree, bool root}) info, {
    required bool isRoot,
    required double alpha,
    required double playing,
    bool withGlow = true,
  }) {
    if (playing > 0) {
      if (withGlow) _playGlow(canvas, c, r, isRoot, playing);
      canvas.drawCircle(
        c,
        r + 3 + 5 * (1 - playing),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Pc.text.withValues(alpha: 0.7 * playing),
      );
    }
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.saveLayer(rect.inflate(16), Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
    paintGlassDot(canvas, RRect.fromRectAndRadius(rect, Radius.circular(r)), r, root: isRoot);
    final label = degrees ? info.degree : info.note;
    _text(
      canvas,
      label,
      c + const Offset(0, 0.5),
      PcFonts.style(
        size: label.length > 2 ? r * 0.72 : r * 0.86,
        weight: FontWeight.w600,
        letterSpacingEm: -0.04,
        color: isRoot ? const Color(0xFF15161C) : Colors.white,
      ),
    );
    canvas.restore();
  }

  /// The halo around the note being played.
  void _playGlow(Canvas canvas, Offset c, double r, bool isRoot, double playing) {
    paintSoftGlow(
      canvas,
      c,
      r * (1.6 + playing),
      12,
      (isRoot ? const Color(0xFFFFF4DC) : Pc.accent).withValues(alpha: 0.6 * playing),
    );
  }

  void _text(Canvas canvas, String s, Offset center, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_ScaleNeckPainter old) =>
      old.from != from || old.to != to || old.degrees != degrees || old.flash != flash;
}
