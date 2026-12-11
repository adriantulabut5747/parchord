import 'package:material_ui/material_ui.dart';

import '../pitch/notes.dart';
import '../theme/parchord_theme.dart';

/// The six strings, laid out on a 3+3 headstock the way they sit on a guitar:
/// low E, A and D on the left, G, B and high E on the right. Each tuning key
/// is a button; the string you're tuning lights up down to the nut.
class HeadstockPicker extends StatelessWidget {
  const HeadstockPicker({
    super.key,
    required this.strings,
    required this.active,
    required this.pinned,
    required this.onPick,
    this.rowGap = 50,
  });

  final List<Note> strings;
  final int active;
  final int? pinned;
  final ValueChanged<int> onPick;

  /// Distance between tuning keys; smaller on short phones.
  final double rowGap;

  /// String index for each key, top to bottom: left side then right side.
  static const _left = [2, 1, 0];
  static const _right = [3, 4, 5];

  static const button = 46.0;
  static const _keyReach = 80.0;

  @override
  Widget build(BuildContext context) {
    final top = button / 2;
    final nutY = top + rowGap * 2 + 26;
    final height = nutY + 22;
    const width = (_keyReach + button / 2) * 2;

    Widget key(int string, int row, bool left) {
      final cx = width / 2 + (left ? -_keyReach : _keyReach);
      final cy = top + row * rowGap;
      return Positioned(
        left: cx - button / 2,
        top: cy - button / 2,
        child: _KeyButton(
          note: strings[string],
          on: string == active,
          pinned: string == pinned,
          onTap: () => onPick(string),
        ),
      );
    }

    return Semantics(
      container: true,
      label: pinned == null
          ? 'Strings, picked automatically'
          : 'Strings, tuning ${strings[pinned!].label}',
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _HeadstockPainter(
                  active: active,
                  top: top,
                  rowGap: rowGap,
                  nutY: nutY,
                  reach: _keyReach - button / 2,
                ),
              ),
            ),
            for (var r = 0; r < 3; r++) key(_left[r], r, true),
            for (var r = 0; r < 3; r++) key(_right[r], r, false),
          ],
        ),
      ),
    );
  }
}

class _HeadstockPainter extends CustomPainter {
  _HeadstockPainter({
    required this.active,
    required this.top,
    required this.rowGap,
    required this.nutY,
    required this.reach,
  });

  final int active;
  final double top;
  final double rowGap;
  final double nutY;

  /// How far a key's shaft runs out from the post to its button.
  final double reach;

  static const _postX = 16.0;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final headTop = top - 20;
    final headW = 54.0;

    // The headstock body.
    final body = Path()
      ..moveTo(cx - 17, nutY)
      ..cubicTo(
        cx - headW / 2 - 4,
        nutY - 18,
        cx - headW / 2 - 2,
        headTop + 40,
        cx - headW / 2 + 4,
        headTop + 10,
      )
      ..quadraticBezierTo(cx - 8, headTop - 6, cx + 6, headTop)
      ..quadraticBezierTo(cx + headW / 2, headTop + 2, cx + headW / 2 - 2, headTop + 22)
      ..cubicTo(cx + headW / 2 + 2, headTop + 60, cx + headW / 2 + 4, nutY - 18, cx + 17, nutY)
      ..close();
    final bounds = body.getBounds();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF23253A), Color(0xFF15161E)],
        ).createShader(bounds),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = const LinearGradient(colors: [Color(0x55C3CAFF), Color(0x14C3CAFF)])
            .createShader(bounds),
    );

    // Neck below the nut.
    final neck = Rect.fromLTRB(cx - 17, nutY + 3, cx + 17, size.height);
    canvas.drawRect(
      neck,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A1B26), Color(0x001A1B26)],
        ).createShader(neck),
    );
    // Nut.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - 18, nutY - 1.5, cx + 18, nutY + 3),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFFD9D9D2),
    );

    // Key shafts, posts and strings.
    final shaft = Paint()
      ..color = const Color(0x33F3F3F1)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const gauges = [1.9, 1.6, 1.35, 1.1, 0.9, 0.8];
    for (var s = 0; s < 6; s++) {
      final left = s < 3;
      final row = left ? 2 - s : s - 3;
      final y = top + row * rowGap;
      final post = Offset(cx + (left ? -_postX : _postX), y);
      final keyEnd = Offset(cx + (left ? -reach - 6 : reach + 6), y);
      canvas.drawLine(post, keyEnd, shaft);

      final nutX = cx - 12.5 + s * 5;
      final on = s == active;
      final string = Path()
        ..moveTo(post.dx, post.dy)
        ..lineTo(nutX, nutY)
        ..lineTo(nutX, size.height);
      if (on) {
        canvas.drawPath(
          string,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = gauges[s] + 4
            ..color = Pc.accent.withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
      }
      canvas.drawPath(
        string,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = gauges[s]
          ..color = on ? Pc.accent : const Color(0x73F3F3F1),
      );
      canvas.drawCircle(post, 4.5, Paint()..color = const Color(0xFF0F1015));
      canvas.drawCircle(
        post,
        4.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = on ? Pc.accent : const Color(0x40F3F3F1),
      );
    }
  }

  @override
  bool shouldRepaint(_HeadstockPainter old) =>
      old.active != active || old.rowGap != rowGap || old.nutY != nutY;
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({
    required this.note,
    required this.on,
    required this.pinned,
    required this.onTap,
  });

  final Note note;
  final bool on;
  final bool pinned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = on ? Pc.onAccent : Pc.text;
    return Semantics(
      button: true,
      selected: on,
      label: pinned
          ? 'Tuning ${note.label}. Tap to pick strings automatically'
          : 'Tune ${note.label}',
      excludeSemantics: true,
      child: Material(
        color: on ? Pc.text : Pc.surface,
        shape: CircleBorder(side: BorderSide(color: on ? Pc.text : const Color(0x33F3F3F1))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: HeadstockPicker.button,
            child: Center(
              child: Text.rich(
                TextSpan(
                  text: note.name,
                  style: PcFonts.style(
                    size: 16,
                    weight: FontWeight.w500,
                    letterSpacingEm: -0.02,
                    color: ink,
                  ),
                  children: [
                    TextSpan(
                      text: '${note.octave}',
                      style: PcFonts.style(size: 10, color: ink.withValues(alpha: 0.6)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
