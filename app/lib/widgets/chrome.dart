import 'package:material_ui/material_ui.dart';

import '../theme/parchord_theme.dart';
import 'grain.dart';
import 'mark.dart';

/// The top bar: the pick mark, the name and the hamburger, which opens
/// settings. With [middle], such as the Tools tab's row of tools, the name
/// gives way to it and the pick mark stays.
class AppHeader extends StatelessWidget {
  const AppHeader({super.key, required this.onSettings, this.onLogo, this.middle});

  final VoidCallback onSettings;
  final VoidCallback? onLogo;
  final Widget? middle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: Padding(
        padding: EdgeInsets.only(left: 20, right: middle == null ? 20 : 12),
        child: Row(
          children: [
            Semantics(
              button: onLogo != null,
              label: 'parchord menu',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: onLogo,
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    const PickMark(size: 28),
                    if (middle == null) ...[
                      const SizedBox(width: 8),
                      Text(
                        'parchord',
                        style: PcFonts.style(
                          size: 20,
                          weight: FontWeight.w500,
                          letterSpacingEm: -0.03,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (middle == null)
              const Spacer()
            else ...[
              const SizedBox(width: 6),
              Expanded(child: middle!),
            ],
            CircleIconButton(
              tooltip: 'Settings',
              onPressed: onSettings,
              child: const CustomPaint(size: Size(16, 16), painter: _MenuLinesPainter()),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuLinesPainter extends CustomPainter {
  const _MenuLinesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Pc.text
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final x1 = size.width * 4 / 24, x2 = size.width * 20 / 24;
    for (final y in [6, 12, 18]) {
      final dy = size.height * y / 24;
      canvas.drawLine(Offset(x1, dy), Offset(x2, dy), p);
    }
  }

  @override
  bool shouldRepaint(_MenuLinesPainter oldDelegate) => false;
}

/// A round outlined button, 40px, with a 48px touch area.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onPressed,
          radius: 24,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Pc.border),
                ),
                alignment: Alignment.center,
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The white pill button with a blue circle arrow, like "Tune up".
class ArrowPillButton extends StatelessWidget {
  const ArrowPillButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(999)),
          boxShadow: Pc.heroShadow,
        ),
        child: Material(
          color: Pc.text,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.only(left: 24, right: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: PcFonts.style(size: 17, color: Pc.onAccent)),
                    const SizedBox(width: 14),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(color: Pc.blue, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: const CustomPaint(size: Size(16, 16), painter: _ArrowPainter()),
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

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final p = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(const Offset(7, 17), const Offset(17, 7), p);
    canvas.drawPath(
      Path()
        ..moveTo(8, 7)
        ..lineTo(17, 7)
        ..lineTo(17, 16),
      p,
    );
  }

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) => false;
}

/// A tool that opens from the Menu on its own page: a back button, the tool's
/// name, the same glow and film grain as the tabs.
class ToolPage extends StatelessWidget {
  const ToolPage({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  static Route<void> route(String title, Widget child) => PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (context, a, b) => ToolPage(title: title, child: child),
    transitionsBuilder: (context, a, b, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const Positioned(
            left: -80,
            right: -80,
            top: -160,
            height: 420,
            child: BlueGlow(fromBottom: false, strength: 0.16),
          ),
          SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: 64,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        CircleIconButton(
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                          child: const CustomPaint(size: Size(16, 16), painter: _BackPainter()),
                        ),
                        const SizedBox(width: 6),
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: PcFonts.style(
                              size: 20,
                              weight: FontWeight.w500,
                              letterSpacingEm: -0.03,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: child),
              ],
            ),
          ),
          const Positioned.fill(child: Grain()),
        ],
      ),
    );
  }
}

class _BackPainter extends CustomPainter {
  const _BackPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Pc.text
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.6, size.height * 0.2)
        ..lineTo(size.width * 0.3, size.height * 0.5)
        ..lineTo(size.width * 0.6, size.height * 0.8),
      p,
    );
  }

  @override
  bool shouldRepaint(_BackPainter old) => false;
}
