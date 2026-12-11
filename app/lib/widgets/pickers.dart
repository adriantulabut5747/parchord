import 'package:material_ui/material_ui.dart';

import '../chords/chord_theory.dart';
import '../theme/parchord_theme.dart';

/// Pickers shared by the chord, scale and progression screens.

class ScrollRow extends StatefulWidget {
  const ScrollRow({
    super.key,
    required this.children,
    required this.selected,
    required this.itemExtent,
  });

  final List<Widget> children;
  final int selected;
  final double? itemExtent;

  @override
  State<ScrollRow> createState() => ScrollRowState();
}

class ScrollRowState extends State<ScrollRow> {
  final _keys = <GlobalKey>[];

  @override
  void didUpdateWidget(ScrollRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _keys.length > widget.selected ? _keys[widget.selected].currentContext : null;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.5,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    while (_keys.length < widget.children.length) {
      _keys.add(GlobalKey());
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (var i = 0; i < widget.children.length; i++)
            Padding(
              key: _keys[i],
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: widget.children[i],
            ),
        ],
      ),
    );
  }
}

class RootKey extends StatelessWidget {
  const RootKey({super.key, required this.root, required this.selected, required this.onTap});

  final Root root;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? Pc.onAccent : Pc.text;
    return Semantics(
      button: true,
      selected: selected,
      label: root.enharmonic == null ? root.name : '${root.name}, also ${root.enharmonic}',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? Pc.text : Pc.surface,
          border: Border.all(color: selected ? Pc.text : const Color(0x33F3F3F1)),
          boxShadow: selected
              ? const [BoxShadow(color: Color(0x663446F0), blurRadius: 18, offset: Offset(0, 6))]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Text(
                root.name,
                style: PcFonts.style(
                  size: 16,
                  weight: FontWeight.w500,
                  letterSpacingEm: -0.02,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LabelPill extends StatelessWidget {
  const LabelPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.semanticsLabel,
  });

  final String label;
  final String? semanticsLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel ?? label,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        height: 44,
        decoration: ShapeDecoration(
          shape: StadiumBorder(side: BorderSide(color: selected ? Pc.text : Pc.border)),
          color: selected ? Pc.text : Colors.transparent,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: PcFonts.style(
                    size: 15,
                    weight: selected ? FontWeight.w500 : FontWeight.w400,
                    color: selected ? Pc.onAccent : Pc.text.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Segmented extends StatelessWidget {
  const Segmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.semanticsFor,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  /// What a screen reader says for each label.
  final String Function(String label)? semanticsFor;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Pc.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Pc.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
              button: true,
              selected: i == selected,
              label: semanticsFor?.call(labels[i]) ?? labels[i],
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => onSelected(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? const Color(0x1FF3F3F1) : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    labels[i],
                    style: PcFonts.style(size: 13, color: i == selected ? Pc.text : Pc.muted),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
