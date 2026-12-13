import 'package:material_ui/material_ui.dart';

import '../theme/parchord_theme.dart';

/// The five places in the bottom bar, left to right.
enum NavTab {
  tools('Tools'),
  splitter('Splitter'),
  menu('Menu'),
  simulator('Simulator'),
  player('Player');

  const NavTab(this.label);
  final String label;
}

/// The floating bar at the bottom of every screen: Tools and Splitter on the
/// left, Simulator and Player on the right, and the Menu circle raised in
/// the middle.
class MenuNav extends StatelessWidget {
  const MenuNav({super.key, required this.selected, required this.onSelected});

  final NavTab selected;
  final ValueChanged<NavTab> onSelected;

  /// The bar's height, and how far the Menu circle rises above it.
  static const barHeight = 60.0, rise = 22.0, circle = 60.0;

  @override
  Widget build(BuildContext context) {
    Widget side(NavTab t) => Expanded(
      child: _NavItem(tab: t, selected: t == selected, onTap: () => onSelected(t)),
    );
    return SizedBox(
      height: barHeight + rise,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: barHeight,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Pc.navGlass,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Pc.border),
              ),
              child: Row(
                children: [
                  side(NavTab.tools),
                  const SizedBox(width: 2),
                  side(NavTab.splitter),
                  // Room for the circle and its label.
                  const SizedBox(width: circle + 12),
                  side(NavTab.simulator),
                  const SizedBox(width: 2),
                  side(NavTab.player),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            bottom: 0,
            left: 0,
            right: 0,
            child: Center(
              child: _MenuCircle(
                selected: selected == NavTab.menu,
                onTap: () => onSelected(NavTab.menu),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.selected, required this.onTap});

  final NavTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Pc.onAccent : Pc.muted;
    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: Material(
        color: selected ? Pc.text : Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CustomPaint(size: const Size(20, 20), painter: NavIconPainter(tab, color)),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tab.label,
                  maxLines: 1,
                  style: PcFonts.style(
                    size: 12,
                    weight: selected ? FontWeight.w500 : FontWeight.w400,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The raised Menu button: blue when you're elsewhere, white and glowing
/// when the Menu is open.
class _MenuCircle extends StatelessWidget {
  const _MenuCircle({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const d = MenuNav.circle;
    return Semantics(
      selected: selected,
      button: true,
      label: 'Menu',
      excludeSemantics: true,
      child: SizedBox(
        width: d + 12,
        height: MenuNav.barHeight + MenuNav.rise,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              width: d,
              height: d,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? Pc.text : Pc.blue,
                // A ring of the page colour makes the circle sit in a notch.
                border: Border.all(color: Pc.background, width: 5),
                boxShadow: [
                  BoxShadow(
                    color: Pc.blue.withValues(alpha: selected ? 0.55 : 0.35),
                    blurRadius: selected ? 28 : 18,
                    spreadRadius: selected ? 2 : 0,
                  ),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: Center(
                    child: CustomPaint(
                      size: const Size(22, 22),
                      painter: _GridPainter(selected ? Pc.onAccent : const Color(0xFFFFFFFF)),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: MenuNav.barHeight + MenuNav.rise - d,
              child: GestureDetector(
                onTap: onTap,
                behavior: HitTestBehavior.opaque,
                child: Center(
                  child: Text(
                    'Menu',
                    style: PcFonts.style(
                      size: 12,
                      weight: selected ? FontWeight.w500 : FontWeight.w400,
                      color: selected ? Pc.text : Pc.muted,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nine dots: every tool.
class _GridPainter extends CustomPainter {
  const _GridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final r = size.width * 0.085;
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        canvas.drawCircle(
          Offset(size.width * (0.18 + 0.32 * i), size.height * (0.18 + 0.32 * j)),
          r,
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.color != color;
}

/// The bar's line icons, drawn on a 24 by 24 grid.
class NavIconPainter extends CustomPainter {
  const NavIconPainter(this.tab, this.color);

  final NavTab tab;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (tab) {
      case NavTab.tools:
        // A tuning fork.
        canvas.drawPath(
          Path()
            ..moveTo(8, 3)
            ..lineTo(8, 10)
            ..arcToPoint(const Offset(16, 10), radius: const Radius.circular(4), clockwise: false)
            ..lineTo(16, 3),
          p,
        );
        canvas.drawLine(const Offset(12, 14), const Offset(12, 21), p);
      case NavTab.splitter:
        // One line splitting into three.
        canvas.drawLine(const Offset(3, 12), const Offset(9, 12), p);
        canvas.drawPath(
          Path()
            ..moveTo(9, 12)
            ..quadraticBezierTo(13, 12, 15, 6)
            ..lineTo(21, 6),
          p,
        );
        canvas.drawLine(const Offset(9, 12), const Offset(21, 12), p);
        canvas.drawPath(
          Path()
            ..moveTo(9, 12)
            ..quadraticBezierTo(13, 12, 15, 18)
            ..lineTo(21, 18),
          p,
        );
      case NavTab.simulator:
        // A drum and its sticks.
        canvas.drawOval(const Rect.fromLTRB(4, 10, 20, 15), p);
        canvas.drawPath(
          Path()
            ..moveTo(4, 12.5)
            ..lineTo(4, 18)
            ..arcToPoint(
              const Offset(20, 18),
              radius: const Radius.elliptical(8, 2.5),
              clockwise: false,
            )
            ..lineTo(20, 12.5),
          p,
        );
        canvas.drawLine(const Offset(9, 11), const Offset(5, 3), p);
        canvas.drawLine(const Offset(15, 11), const Offset(19, 3), p);
      case NavTab.player:
        // Lyric lines and a play sign.
        canvas.drawLine(const Offset(3, 6), const Offset(15, 6), p);
        canvas.drawLine(const Offset(3, 11), const Offset(13, 11), p);
        canvas.drawLine(const Offset(3, 16), const Offset(9, 16), p);
        canvas.drawPath(
          Path()
            ..moveTo(14, 13.5)
            ..lineTo(14, 20.5)
            ..lineTo(20, 17)
            ..close(),
          p,
        );
      case NavTab.menu:
        break;
    }
  }

  @override
  bool shouldRepaint(NavIconPainter old) => old.tab != tab || old.color != color;
}

/// The row of tools in the header of the Tools tab. The open tool scrolls into
/// view, so a tool picked on the Menu is never hidden off the edge.
class ToolSwitcher extends StatefulWidget {
  const ToolSwitcher({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<ToolSwitcher> createState() => _ToolSwitcherState();
}

class _ToolSwitcherState extends State<ToolSwitcher> {
  late final _keys = [for (final _ in widget.labels) GlobalKey()];
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _reveal(animate: false);
  }

  @override
  void didUpdateWidget(ToolSwitcher old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal(animate: true);
  }

  void _reveal({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final chip = _keys[widget.selected].currentContext?.findRenderObject() as RenderBox?;
      final view = context.findRenderObject() as RenderBox?;
      if (chip == null || view == null) return;
      // Scrolls only when the tool is cut off, just far enough to show it.
      const edge = 16.0;
      final left = chip.localToGlobal(Offset.zero, ancestor: view).dx;
      final right = left + chip.size.width;
      var by = 0.0;
      if (right > view.size.width - edge) by = right - (view.size.width - edge);
      if (left < edge) by = left - edge;
      if (by == 0) return;
      final p = _scroll.position;
      final to = (p.pixels + by).clamp(p.minScrollExtent, p.maxScrollExtent);
      if (animate) {
        _scroll.animateTo(
          to,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scroll.jumpTo(to);
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Fades out at both ends, so a cut-off tool reads as more to scroll.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
        stops: [0, 0.06, 0.94, 1],
      ).createShader(r),
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(
          children: [
            for (var i = 0; i < widget.labels.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              _chip(i),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chip(int i) {
    final on = i == widget.selected;
    return Semantics(
      key: _keys[i],
      selected: on,
      button: true,
      label: widget.labels[i],
      excludeSemantics: true,
      child: Material(
        color: on ? Pc.text : Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: on ? Pc.text : Pc.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onSelected(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Text(
              widget.labels[i],
              style: PcFonts.style(
                size: 14,
                weight: on ? FontWeight.w500 : FontWeight.w400,
                color: on ? Pc.onAccent : Pc.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
