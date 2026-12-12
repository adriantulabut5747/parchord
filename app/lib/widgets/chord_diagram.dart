import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../chords/chord_theory.dart';
import '../chords/voicings.dart';
import '../theme/parchord_theme.dart';
import 'still_cache.dart';

/// What the dots on a chord diagram say.
enum DotLabel { fingers, notes }

/// A chord shape on a short length of rosewood neck: bone nut, nickel frets,
/// pearl inlays and glass finger dots. Changing the shape slides the neck to
/// the new position and moves each finger to its new fret.
class ChordDiagram extends StatefulWidget {
  const ChordDiagram({
    super.key,
    required this.chord,
    required this.voicing,
    this.label = DotLabel.fingers,
    this.lefty = false,
    this.ringing,
  });

  final Chord chord;
  final Voicing voicing;
  final DotLabel label;

  /// Mirror the diagram for left-handed players.
  final bool lefty;

  /// How much each string is ringing (0 to 1), to make it shimmer when the
  /// chord is strummed. Null when nothing plays.
  final ValueListenable<List<double>>? ringing;

  @override
  State<ChordDiagram> createState() => _ChordDiagramState();
}

class _ChordDiagramState extends State<ChordDiagram> with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  late Voicing _from = widget.voicing;
  late Chord _fromChord = widget.chord;
  final _boardCache = StillCache();
  final _topCache = StillCache();

  @override
  void didUpdateWidget(ChordDiagram old) {
    super.didUpdateWidget(old);
    if (old.voicing.tab != widget.voicing.tab || old.chord.symbol != widget.chord.symbol) {
      // Start from wherever the dots are right now, so quick taps chain.
      _from = old.voicing;
      _fromChord = old.chord;
      final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      _move.value = still ? 1 : 0;
      if (!still) _move.forward();
    }
  }

  @override
  void dispose() {
    _move.dispose();
    _boardCache.dispose();
    _topCache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.voicing;
    final notes = [
      for (var s = 0; s < 6; s++)
        v.pitchClasses[s] == null ? null : widget.chord.nameOf(v.pitchClasses[s]!),
    ];
    final semantics = StringBuffer('${widget.chord.spokenName}, ${v.positionLabel}. ');
    const strings = ['low E', 'A', 'D', 'G', 'B', 'high E'];
    for (var s = 0; s < 6; s++) {
      final f = v.frets[s];
      semantics.write(
        '${strings[s]} string ${f < 0
            ? 'not played'
            : v.ringsOpen(s)
            ? 'open, ${notes[s]}'
            : 'fret $f, finger ${v.fingers[s]}, ${notes[s]}'}. ',
      );
    }
    return Semantics(
      label: semantics.toString(),
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: 0.86,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: ChordDiagramPainter(
              from: _from,
              to: v,
              fromChord: _fromChord,
              chord: widget.chord,
              progress: CurvedAnimation(parent: _move, curve: Curves.easeOutCubic),
              label: widget.label,
              lefty: widget.lefty,
              ringing: widget.ringing,
              boardCache: _boardCache,
              topCache: _topCache,
              pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
            ),
          ),
        ),
      ),
    );
  }
}

class ChordDiagramPainter extends CustomPainter {
  ChordDiagramPainter({
    required this.from,
    required this.to,
    required this.fromChord,
    required this.chord,
    required this.progress,
    required this.label,
    required this.lefty,
    this.ringing,
    this.boardCache,
    this.topCache,
    this.pixelRatio = 1,
  }) : super(repaint: Listenable.merge([progress, ?ringing]));

  /// Keeps the wooden board between frames while it isn't sliding, so a
  /// strummed chord only redraws its strings and dots.
  final StillCache? boardCache;

  /// Keeps the dots and labels between frames once they have settled.
  final StillCache? topCache;
  final double pixelRatio;

  final Voicing from;
  final Voicing to;
  final Chord fromChord;
  final Chord chord;
  final Animation<double> progress;
  final DotLabel label;
  final bool lefty;
  final ValueListenable<List<double>>? ringing;

  /// Frets shown at once.
  static const rows = 5;

  static const _bone = Color(0xFFE9E4D6);
  static const _woodTop = Color(0xFF2A2125);
  static const _woodBottom = Color(0xFF1B1619);

  double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final w = size.width;
    final h = size.height;

    // Layout: markers above, the board, note names below.
    const markerH = 30.0;
    const footH = 44.0;
    final labelW = w * 0.13;
    final boardRect = Rect.fromLTRB(labelW, markerH, w - labelW * 0.55, h - footH);
    final stringGap = boardRect.width / 6;
    final fretGap = boardRect.height / rows;
    double stringX(int s) {
      final i = lefty ? 5 - s : s;
      return boardRect.left + stringGap * (i + 0.5);
    }

    // The window slides along the neck from one position to the next.
    final base = _lerp(from.baseFret.toDouble(), to.baseFret.toDouble(), t);
    double wireY(double k) => boardRect.top + (k - (base - 1)) * fretGap;
    double dotY(double fret) => wireY(fret - 0.5);

    final cache = boardCache;
    if (cache != null && base == base.roundToDouble()) {
      cache.paint(
        canvas,
        size,
        pixelRatio,
        base,
        (canvas) => _board(canvas, boardRect, base, fretGap, wireY),
        pad: 40,
      );
    } else {
      _board(canvas, boardRect, base, fretGap, wireY);
    }

    // Strings, low E thickest. Wound strings are warmer.
    const gauges = [2.6, 2.2, 1.8, 1.4, 1.1, 0.9];
    final ring = ringing?.value;
    for (var s = 0; s < 6; s++) {
      final x = stringX(s);
      final mutedTo = to.frets[s] < 0, mutedFrom = from.frets[s] < 0;
      final playing = _lerp(mutedFrom ? 0.0 : 1.0, mutedTo ? 0.0 : 1.0, t);
      final r = ring == null ? 0.0 : ring[s];
      final base = s < 3 ? const Color(0xFFC9B99A) : const Color(0xFFD9D9D6);
      final color = Color.lerp(base.withValues(alpha: 0.28), base, 0.35 + 0.65 * playing)!;
      final path = Path();
      if (r > 0.01) {
        // A plucked string blurs into a narrow shimmer.
        const segments = 24;
        final phase = DateTime.now().microsecondsSinceEpoch / 1e6 * 40 + s;
        for (var i = 0; i <= segments; i++) {
          final y = boardRect.top + boardRect.height * i / segments;
          final env = math.sin(math.pi * i / segments);
          final dx = math.sin(phase + i * 0.9) * r * 2.4 * env;
          i == 0 ? path.moveTo(x + dx, y) : path.lineTo(x + dx, y);
        }
        // The glow is two soft strokes rather than a blur: on the web a blur
        // per string per frame is what made strumming stutter.
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = gauges[s] + 11
            ..strokeCap = StrokeCap.round
            ..color = Pc.accent.withValues(alpha: 0.07 * r),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = gauges[s] + 5
            ..strokeCap = StrokeCap.round
            ..color = Pc.accent.withValues(alpha: 0.13 * r),
        );
      } else {
        path
          ..moveTo(x, boardRect.top)
          ..lineTo(x, boardRect.bottom);
      }
      // Shadow first, so the string sits above the wood.
      canvas.drawPath(
        path.shift(const Offset(1.2, 0)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = gauges[s]
          ..color = const Color(0x66000000),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = gauges[s]
          ..color = Color.lerp(color, Pc.accent, r * 0.8)!,
      );
    }

    // Everything above the strings: markers, capo, barres, dots and the
    // names under the board. Once the dots have settled it is drawn once and
    // copied, so a ringing strum only redraws the strings.
    void top(Canvas canvas) {
      // Open and muted markers above the nut.
      for (var s = 0; s < 6; s++) {
        final x = stringX(s);
        final y = markerH / 2 - 1;
        _marker(
          canvas,
          Offset(x, y),
          from.ringsOpen(s) ? 0 : from.frets[s],
          fromChord,
          from,
          s,
          1 - t,
        );
        _marker(canvas, Offset(x, y), to.ringsOpen(s) ? 0 : to.frets[s], chord, to, s, t);
      }

      // Barres, under the dots.
      canvas.save();
      canvas.clipRect(boardRect.inflate(2));
      // The capo, clamped just behind its fret wire, slides with the window.
      if (from.capo > 0 || to.capo > 0) {
        final c0 = from.capo > 0 ? from.capo : to.capo, c1 = to.capo > 0 ? to.capo : from.capo;
        final opacity = from.capo > 0 && to.capo > 0 ? 1.0 : (to.capo > 0 ? t : 1 - t);
        _capo(canvas, boardRect, wireY(_lerp(c0.toDouble(), c1.toDouble(), t)), fretGap, opacity);
      }
      for (final b in from.barres) {
        _barre(canvas, b, stringX, dotY, stringGap, fretGap, 1 - t);
      }
      for (final b in to.barres) {
        _barre(canvas, b, stringX, dotY, stringGap, fretGap, t);
      }

      // Finger dots. A finger that stays fretted glides to its new fret; one
      // that comes or goes fades and scales.
      final radius = math.min(stringGap, fretGap) * 0.38;
      for (var s = 0; s < 6; s++) {
        // A string ringing against the capo has no finger, so no dot.
        final f0 = from.ringsOpen(s) ? 0 : from.frets[s], f1 = to.ringsOpen(s) ? 0 : to.frets[s];
        final x = stringX(s);
        final inBarre1 = to.barres.any(
          (b) => b.fret == f1 && s >= b.fromString && s <= b.toString_,
        );
        final inBarre0 = from.barres.any(
          (b) => b.fret == f0 && s >= b.fromString && s <= b.toString_,
        );
        if (f0 > 0 && f1 > 0) {
          final y = dotY(_lerp(f0.toDouble(), f1.toDouble(), t));
          final barreHere = t > 0.5 ? inBarre1 : inBarre0;
          if (barreHere && !_isBarreLabelString(t > 0.5 ? to : from, s)) continue;
          _dot(
            canvas,
            Offset(x, y),
            radius,
            s,
            t > 0.5 ? to : from,
            t > 0.5 ? chord : fromChord,
            1,
            barre: barreHere,
          );
        } else {
          if (f0 > 0 && (!inBarre0 || _isBarreLabelString(from, s))) {
            _dot(
              canvas,
              Offset(x, dotY(f0.toDouble())),
              radius * (0.6 + 0.4 * (1 - t)),
              s,
              from,
              fromChord,
              1 - t,
              barre: inBarre0,
            );
          }
          if (f1 > 0 && (!inBarre1 || _isBarreLabelString(to, s))) {
            _dot(
              canvas,
              Offset(x, dotY(f1.toDouble())),
              radius * (0.6 + 0.4 * t),
              s,
              to,
              chord,
              t,
              barre: inBarre1,
            );
          }
        }
      }
      canvas.restore();

      // Position label beside the first fret when away from the nut.
      final away = ((base - 1) / 1).clamp(0.0, 1.0);
      if (away > 0.01) {
        final shown = t > 0.5 ? to.baseFret : from.baseFret;
        final opacity = shown > 1 ? (t > 0.5 ? t : 1 - t) * 2 - 1 : 0.0;
        if (opacity > 0) {
          _text(
            canvas,
            '${shown}fr',
            Offset(labelW / 2 - 2, dotY(shown.toDouble())),
            PcFonts.style(size: 13, color: Pc.muted.withValues(alpha: opacity.clamp(0, 1))),
          );
        }
      }

      // Under the board: the interval each string plays.
      for (var s = 0; s < 6; s++) {
        final x = stringX(s);
        final pc = to.pitchClasses[s];
        if (pc == null) continue;
        final i = chord.intervalOf(pc);
        final root = i?.degree == 1;
        _text(
          canvas,
          chord.nameOf(pc),
          Offset(x, boardRect.bottom + 14),
          PcFonts.style(
            size: 13,
            weight: FontWeight.w500,
            color: root ? Pc.text : Pc.text.withValues(alpha: 0.8),
          ),
          opacity: t,
        );
        _text(
          canvas,
          i?.label ?? '',
          Offset(x, boardRect.bottom + 31),
          PcFonts.style(size: 11, color: root ? Pc.accent : Pc.muted),
          opacity: t,
        );
      }
    }

    final settled = topCache;
    if (settled != null && t >= 1) {
      settled.paint(
        canvas,
        size,
        pixelRatio,
        (to.tab, to.capo, to.baseFret, chord.symbol, label, lefty),
        top,
        pad: 24,
      );
    } else {
      top(canvas);
    }
  }

  /// The string whose dot carries a barre's label: the one under the finger
  /// tip, which is the barre's lowest string.
  bool _isBarreLabelString(Voicing v, int s) => false;

  void _board(Canvas canvas, Rect r, double base, double fretGap, double Function(double) wireY) {
    final rr = RRect.fromRectAndCorners(
      r,
      bottomLeft: const Radius.circular(10),
      bottomRight: const Radius.circular(10),
    );
    // Soft shadow under the neck.
    canvas.drawRRect(
      rr.shift(const Offset(0, 10)),
      Paint()
        ..color = const Color(0x88000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = ui.Gradient.linear(
          r.topLeft,
          r.topRight,
          const [_woodBottom, _woodTop, Color(0xFF2E2428), _woodTop, _woodBottom],
          const [0, 0.25, 0.5, 0.75, 1],
        ),
    );

    canvas.save();
    canvas.clipRRect(rr);
    // Wood grain running along the neck. It moves with the neck when the
    // position changes.
    final rng = math.Random(11);
    final shift = (base - 1) * fretGap;
    for (var i = 0; i < 26; i++) {
      final x0 = r.left + rng.nextDouble() * r.width;
      final amp = 1.5 + rng.nextDouble() * 4;
      final freq = 0.01 + rng.nextDouble() * 0.02;
      final ph = rng.nextDouble() * 6;
      final path = Path();
      for (var y = r.top - 4; y <= r.bottom + 4; y += 6) {
        final x = x0 + math.sin((y + shift) * freq + ph) * amp;
        y == r.top - 4 ? path.moveTo(x, y) : path.lineTo(x, y);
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

    // Pearl inlays on frets 3, 5, 7, 9, 15 and 17; two at 12.
    final first = (base - 1).floor();
    for (var fret = math.max(1, first); fret <= first + rows + 1; fret++) {
      final yy = wireY(fret - 0.5);
      final cx = r.center.dx;
      // Mother-of-pearl blocks, like a jazz neck: wide and faint, so they
      // read as part of the wood and never as a note to play.
      void inlay(double w, double hFrac) {
        final rect = Rect.fromCenter(center: Offset(cx, yy), width: w, height: fretGap * hFrac);
        final rr = RRect.fromRectAndRadius(rect, const Radius.circular(2));
        canvas.drawRRect(
          rr,
          Paint()
            ..shader = ui.Gradient.linear(
              rect.topLeft,
              rect.bottomRight,
              const [Color(0x1CF3E9FF), Color(0x16BFE8E4), Color(0x1EE9D2F0), Color(0x14C9D3FF)],
              const [0, 0.35, 0.7, 1],
            ),
        );
        canvas.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.6
            ..color = const Color(0x14FFFFFF),
        );
      }

      final m = fret % 12;
      if (m == 0) {
        inlay(r.width * 0.62, 0.42);
      } else if (const {3, 5, 7, 9}.contains(m)) {
        inlay(r.width * 0.46, 0.3);
      }
    }

    // Nickel fret wires.
    for (var k = first; k <= first + rows + 1; k++) {
      if (k <= 0) continue;
      final y = wireY(k.toDouble());
      final wire = Rect.fromLTRB(r.left, y - 1.4, r.right, y + 1.4);
      canvas.drawRect(wire.shift(const Offset(0, 1.5)), Paint()..color = const Color(0x55000000));
      canvas.drawRect(
        wire,
        Paint()
          ..shader = ui.Gradient.linear(
            wire.topCenter,
            wire.bottomCenter,
            const [Color(0xFFE4E4E8), Color(0xFF8D8F99), Color(0xFF5B5D66)],
            const [0, 0.5, 1],
          ),
      );
    }
    canvas.restore();

    // The bone nut, when it's in view.
    final nutY = wireY(0);
    if (nutY > r.top - 8) {
      final nut = Rect.fromLTRB(r.left - 1, nutY - 7, r.right + 1, nutY);
      final top = math.max(nut.top, r.top - 7);
      final shown = Rect.fromLTRB(nut.left, top, nut.right, nut.bottom);
      if (shown.height > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(shown, const Radius.circular(2)),
          Paint()
            ..shader = ui.Gradient.linear(
              shown.topCenter,
              shown.bottomCenter,
              const [Color(0xFFF7F4EA), _bone, Color(0xFFBDB6A4)],
              const [0, 0.55, 1],
            ),
        );
      }
    } else {
      // Away from the nut, the board's top edge is a plain fret.
      canvas.drawRect(
        Rect.fromLTRB(r.left, r.top - 1.5, r.right, r.top + 1.5),
        Paint()..color = const Color(0xFF8D8F99),
      );
    }
  }

  void _marker(Canvas canvas, Offset c, int fret, Chord ch, Voicing v, int s, double opacity) {
    if (opacity <= 0.01 || fret > 0) return;
    if (fret < 0) {
      final p = Paint()
        ..color = Pc.muted.withValues(alpha: opacity)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      const d = 4.5;
      canvas.drawLine(c + const Offset(-d, -d), c + const Offset(d, d), p);
      canvas.drawLine(c + const Offset(-d, d), c + const Offset(d, -d), p);
      return;
    }
    final root = ch.intervalOf(v.pitchClasses[s]!)?.degree == 1;
    canvas.drawCircle(
      c,
      6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = (root ? Pc.accent : Pc.text.withValues(alpha: 0.75)).withValues(alpha: opacity),
    );
    if (root) {
      canvas.drawCircle(c, 2.2, Paint()..color = Pc.accent.withValues(alpha: opacity));
    }
  }

  /// A capo: a rubber pad across every string with a nickel clamp on top.
  void _capo(Canvas canvas, Rect board, double wire, double fretGap, double opacity) {
    if (opacity <= 0.01) return;
    final h = fretGap * 0.3;
    final rect = Rect.fromLTRB(
      board.left - 4,
      wire - h - fretGap * 0.06,
      board.right + 4,
      wire - fretGap * 0.06,
    );
    canvas.saveLayer(rect.inflate(14), Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.shift(const Offset(0, 3)), Radius.circular(h / 2)),
      Paint()
        ..color = const Color(0x99000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(h / 2));
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          const [Color(0xFF5A5E68), Color(0xFF2A2C33), Color(0xFF15161A)],
          const [0, 0.45, 1],
        ),
    );
    // Nickel bar along the top edge.
    final bar = Rect.fromLTRB(rect.left + 3, rect.top + 2, rect.right - 3, rect.top + h * 0.3);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, Radius.circular(bar.height / 2)),
      Paint()
        ..shader = ui.Gradient.linear(bar.topCenter, bar.bottomCenter, const [
          Color(0xFFF4F6FA),
          Color(0xFF9EA3AD),
        ]),
    );
    _text(
      canvas,
      'CAPO',
      rect.center.translate(0, h * 0.12),
      PcFonts.style(
        size: h * 0.42,
        weight: FontWeight.w500,
        color: const Color(0xCCE9E4D6),
        height: 1,
      ),
    );
    canvas.restore();
  }

  void _barre(
    Canvas canvas,
    Barre b,
    double Function(int) stringX,
    double Function(double) dotY,
    double stringGap,
    double fretGap,
    double opacity,
  ) {
    if (opacity <= 0.01) return;
    final y = dotY(b.fret.toDouble());
    final x1 = stringX(b.fromString), x2 = stringX(b.toString_);
    final r = math.min(stringGap, fretGap) * 0.34;
    final rect = Rect.fromLTRB(math.min(x1, x2) - r, y - r, math.max(x1, x2) + r, y + r);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(r));
    canvas.saveLayer(rect.inflate(20), Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    paintGlassDot(canvas, rr, r, root: false);
    canvas.restore();
    // The finger number sits in the middle of the bar, where it can't be
    // clipped by the rounded end.
    final lx = (x1 + x2) / 2;
    final labelText = label == DotLabel.fingers ? '${b.finger}' : '';
    if (labelText.isNotEmpty) {
      _text(
        canvas,
        labelText,
        Offset(lx, y),
        PcFonts.style(size: r * 1.05, weight: FontWeight.w500),
        opacity: opacity,
      );
    }
    if (label == DotLabel.notes) {
      // Name every note the bar frets.
      for (var s = b.fromString; s <= b.toString_; s++) {
        final v = opacity > 0.5 ? to : from;
        final ch = opacity > 0.5 ? chord : fromChord;
        if (v.frets[s] != b.fret) continue;
        _text(
          canvas,
          ch.nameOf(v.pitchClasses[s]!),
          Offset(stringX(s), y),
          PcFonts.style(size: r * 0.9, weight: FontWeight.w500),
          opacity: opacity,
        );
      }
    }
  }

  void _dot(
    Canvas canvas,
    Offset c,
    double r,
    int s,
    Voicing v,
    Chord ch,
    double opacity, {
    bool barre = false,
  }) {
    if (opacity <= 0.01) return;
    final i = ch.intervalOf(v.pitchClasses[s]!);
    final root = i?.degree == 1;
    final rr = RRect.fromRectAndRadius(Rect.fromCircle(center: c, radius: r), Radius.circular(r));
    canvas.saveLayer(rr.outerRect.inflate(20), Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    paintGlassDot(canvas, rr, r, root: root);
    final text = label == DotLabel.fingers ? '${v.fingers[s]}' : ch.nameOf(v.pitchClasses[s]!);
    _text(
      canvas,
      text,
      c,
      PcFonts.style(
        size: r * (text.length > 1 ? 0.85 : 1.05),
        weight: FontWeight.w500,
        letterSpacingEm: -0.02,
        color: root ? Pc.onAccent : Pc.text,
      ),
    );
    canvas.restore();
  }

  void _text(Canvas canvas, String s, Offset center, TextStyle style, {double opacity = 1}) {
    if (opacity <= 0.01) return;
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: style.copyWith(color: style.color!.withValues(alpha: style.color!.a * opacity)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(ChordDiagramPainter old) =>
      old.from != from ||
      old.to != to ||
      old.chord != chord ||
      old.label != label ||
      old.lefty != lefty ||
      old.progress != progress;
}

/// A drop of blue glass, or bone white for the root.
void paintGlassDot(Canvas canvas, RRect rr, double r, {required bool root}) {
  final rect = rr.outerRect;
  canvas.drawRRect(
    rr.shift(const Offset(0, 3)),
    Paint()
      ..color = const Color(0x80000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
  );
  if (!root) {
    canvas.drawRRect(
      rr.inflate(2),
      Paint()
        ..color = Pc.blue.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }
  canvas.drawRRect(
    rr,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset(rect.left + r * 0.7, rect.top + r * 0.6),
        math.max(rect.width, rect.height) * 0.9,
        root
            ? const [Color(0xFFFFFFFF), Color(0xFFEDEBE4), Color(0xFFC9C5B8)]
            : const [Color(0xFF9AA2FF), Color(0xFF3446F0), Color(0xFF1F27A8)],
        const [0, 0.55, 1],
      ),
  );
  canvas.drawRRect(
    rr.deflate(0.5),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [
        root ? const Color(0xFFFFFFFF) : Pc.accent.withValues(alpha: 0.9),
        root ? const Color(0x66A39E90) : Pc.accent.withValues(alpha: 0.1),
      ]),
  );
  // One bright highlight, top left.
  canvas.drawOval(
    Rect.fromCenter(
      center: Offset(rect.left + r * 0.62, rect.top + r * 0.45),
      width: r * 0.6,
      height: r * 0.32,
    ),
    Paint()..color = Colors.white.withValues(alpha: root ? 0.9 : 0.55),
  );
}
