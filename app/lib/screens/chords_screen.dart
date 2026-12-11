import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/speaker.dart';
import '../audio/synth.dart';
import '../chords/chord_library.dart';
import '../chords/chord_theory.dart';
import '../theme/parchord_theme.dart';
import '../widgets/chord_diagram.dart';
import '../widgets/chrome.dart';

/// The chord library: pick a root and a type, see every shape on a piece of
/// neck, swipe between positions.
class ChordsScreen extends StatefulWidget {
  const ChordsScreen({super.key, required this.library, required this.speaker});

  final ChordLibrary library;
  final Speaker speaker;

  @override
  State<ChordsScreen> createState() => _ChordsScreenState();
}

class _ChordsScreenState extends State<ChordsScreen> with SingleTickerProviderStateMixin {
  ChordLibrary get library => widget.library;
  late final Synth _synth = Synth(sampleRate: widget.speaker.sampleRate);
  final _ringing = ValueNotifier<List<double>>(List.filled(6, 0));
  late final Ticker _ticker = createTicker(_decay);
  Duration _last = Duration.zero;
  bool _down = true;
  bool _strummed = false;

  void _decay(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final next = [for (final r in _ringing.value) r * math.exp(-dt * 1.4)];
    if (next.every((r) => r < 0.02)) {
      _ticker.stop();
      _ringing.value = List.filled(6, 0);
      return;
    }
    _ringing.value = next;
  }

  /// Strums the shape on screen, alternating down and up like a real hand.
  void _strum() {
    final v = library.voicing;
    widget.speaker.play(_synth.strum(v.midi, down: _down)).catchError((_) {});
    HapticFeedback.lightImpact();
    final strings = v.sounding;
    final order = _down ? strings : strings.reversed.toList();
    _down = !_down;
    setState(() => _strummed = true);
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    // Each string starts ringing as the pick reaches it.
    for (var k = 0; k < order.length; k++) {
      Future.delayed(Duration(milliseconds: k * 24), () {
        if (!mounted) return;
        final next = [..._ringing.value];
        next[order[k]] = 1;
        _ringing.value = next;
        if (!_ticker.isActive) {
          _last = Duration.zero;
          _ticker.start();
        }
      });
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ringing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: library,
      builder: (context, _) => LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 720;
          final diagramWidth = wide
              ? (c.maxHeight * 0.62).clamp(260.0, 380.0)
              : (c.maxWidth * 0.64).clamp(200.0, 270.0).toDouble();
          final diagram = _DiagramBlock(
            library: library,
            width: diagramWidth.toDouble(),
            ringing: _ringing,
            onStrum: _strum,
            showHint: !_strummed,
          );
          final pickers = _Pickers(library: library);
          if (wide) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(40, 8, 40, 16),
                  child: Row(
                    children: [
                      Expanded(child: Center(child: diagram)),
                      const SizedBox(width: 40),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Title(library: library, centered: false),
                            const SizedBox(height: 32),
                            pickers,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.only(top: 4, bottom: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight - 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _Title(library: library, centered: true),
                  ),
                  const SizedBox(height: 14),
                  diagram,
                  const SizedBox(height: 14),
                  pickers,
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// "C" huge, "maj7" beside it in lavender, the spoken name and the notes.
class _Title extends StatelessWidget {
  const _Title({required this.library, required this.centered});

  final ChordLibrary library;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final chord = library.chord;
    final q = chord.quality;
    final size = centered ? 84.0 : 112.0;
    // The letter huge, its sharp or flat raised beside it, the type in
    // lavender: how chord symbols are set on a printed chart.
    final letter = chord.root.name.substring(0, 1);
    final accidental = chord.root.name.substring(1);
    final name = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          letter,
          style: PcFonts.display(size),
          textHeightBehavior: const TextHeightBehavior(applyHeightToFirstAscent: false),
        ),
        if (accidental.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: size * 0.12, left: 3),
            child: Text(accidental, style: PcFonts.style(size: size * 0.42, height: 1)),
          ),
        if (q.suffix.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: size * 0.1, left: accidental.isEmpty ? 3 : 2),
            child: Text(
              q.suffix,
              style: PcFonts.style(
                size: size * 0.4,
                letterSpacingEm: -0.04,
                height: 1,
                color: Pc.accent,
              ),
            ),
          ),
      ],
    );

    return Semantics(
      liveRegion: true,
      label: '${chord.spokenName}. Notes ${chord.noteNames.join(', ')}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (centered) const SizedBox(width: 48),
              Expanded(
                child: Align(
                  alignment: centered ? Alignment.center : Alignment.centerLeft,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    transitionBuilder: (child, a) => FadeTransition(
                      opacity: a,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(a),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey(chord.symbol),
                      child: SizedBox(height: size * 0.98, child: name),
                    ),
                  ),
                ),
              ),
              CircleIconButton(
                tooltip: 'Find a chord',
                onPressed: () => showFindSheet(context, library),
                child: const CustomPaint(size: Size(16, 16), painter: _SearchPainter()),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${chord.spokenName[0].toUpperCase()}${chord.spokenName.substring(1)}',
                ),
                const TextSpan(text: '  \u00B7  '),
                for (final (k, i) in q.intervals.indexed) ...[
                  if (k > 0) const TextSpan(text: ' '),
                  TextSpan(
                    text: chord.spell(i),
                    style: TextStyle(
                      color: i.degree == 1 ? Pc.text : Pc.text.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ],
            ),
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: PcFonts.style(size: 15, color: Pc.muted),
          ),
        ],
      ),
    );
  }
}

class _DiagramBlock extends StatelessWidget {
  const _DiagramBlock({
    required this.library,
    required this.width,
    required this.ringing,
    required this.onStrum,
    required this.showHint,
  });

  final ChordLibrary library;
  final double width;
  final ValueNotifier<List<double>> ringing;
  final VoidCallback onStrum;
  final bool showHint;

  @override
  Widget build(BuildContext context) {
    final shapes = library.shapes;
    final i = library.shapeIndex;
    final v = library.voicing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          hint: 'Tap to strum. Swipe for other shapes.',
          onTap: onStrum,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onStrum,
            onHorizontalDragEnd: (d) {
              final vx = d.primaryVelocity ?? 0;
              if (vx < -150) _step(library, 1);
              if (vx > 150) _step(library, -1);
            },
            child: SizedBox(
              width: width,
              child: ChordDiagram(
                chord: library.chord,
                voicing: v,
                label: library.showNotes ? DotLabel.notes : DotLabel.fingers,
                lefty: library.lefty,
                ringing: ringing,
              ),
            ),
          ),
        ),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 400),
          opacity: showHint ? 1 : 0,
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Tap the neck to strum it',
              style: PcFonts.style(size: 13, color: Pc.accent.withValues(alpha: 0.8)),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: width + 96,
          child: Row(
            children: [
              _StepButton(
                tooltip: 'Previous shape',
                left: true,
                onPressed: i > 0 ? () => _step(library, -1) : null,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      v.positionLabel,
                      style: PcFonts.style(size: 15),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    _ShapeDots(count: shapes.length, index: i),
                  ],
                ),
              ),
              _StepButton(
                tooltip: 'Next shape',
                left: false,
                onPressed: i < shapes.length - 1 ? () => _step(library, 1) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  static void _step(ChordLibrary library, int d) {
    final before = library.shapeIndex;
    library.setShape(before + d);
    if (library.shapeIndex != before) HapticFeedback.selectionClick();
  }
}

class _ShapeDots extends StatelessWidget {
  const _ShapeDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Shape ${index + 1} of $count',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var k = 0; k < count; k++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: k == index ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: k == index ? Pc.text : const Color(0x40F3F3F1),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.tooltip, required this.left, required this.onPressed});

  final String tooltip;
  final bool left;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final on = onPressed != null;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: on ? 1 : 0.3,
      child: CircleIconButton(
        tooltip: tooltip,
        onPressed: onPressed ?? () {},
        child: CustomPaint(
          size: const Size(14, 14),
          painter: _ArrowHeadPainter(left: left),
        ),
      ),
    );
  }
}

/// Root keys, chord types and the fingers/notes switch.
class _Pickers extends StatelessWidget {
  const _Pickers({required this.library});

  final ChordLibrary library;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _ScrollRow(
          selected: library.rootIndex,
          itemExtent: 52,
          children: [
            for (var i = 0; i < roots.length; i++)
              _RootKey(
                root: roots[i],
                selected: i == library.rootIndex,
                onTap: () {
                  HapticFeedback.selectionClick();
                  library.setRoot(i);
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        _ScrollRow(
          selected: Qualities.all.indexOf(library.quality),
          itemExtent: null,
          children: [
            for (final q in Qualities.all)
              _TypePill(
                quality: q,
                selected: q == library.quality,
                onTap: () {
                  HapticFeedback.selectionClick();
                  library.setQuality(q);
                },
              ),
          ],
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                layoutBuilder: (current, previous) =>
                    Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                child: Text(
                  library.quality.blurb,
                  key: ValueKey(library.quality.id),
                  style: PcFonts.style(size: 14, color: Pc.muted, height: 1.35),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 10,
                children: [
                  _CapoStepper(library: library),
                  _Segmented(
                    labels: const ['Fingers', 'Notes'],
                    selected: library.showNotes ? 1 : 0,
                    onSelected: (i) => library.setShowNotes(i == 1),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Capo: minus, the fret, plus. The chord you hear stays the same; the
/// shape moves to what your hand plays above the capo.
class _CapoStepper extends StatelessWidget {
  const _CapoStepper({required this.library});

  final ChordLibrary library;

  Widget _side(String tooltip, bool plus, VoidCallback? onTap) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      enabled: onTap != null,
      label: tooltip,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: SizedBox.square(
          dimension: 40,
          child: Opacity(
            opacity: onTap == null ? 0.3 : 1,
            child: Center(
              child: CustomPaint(size: const Size(12, 12), painter: _PlusMinusPainter(plus)),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final capo = library.capo;
    return Container(
      height: 44,
      decoration: ShapeDecoration(
        shape: StadiumBorder(side: BorderSide(color: capo > 0 ? Pc.accent : Pc.border)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _side('Capo down a fret', false, capo > 0 ? () => library.setCapo(capo - 1) : null),
          Semantics(
            label: capo == 0 ? 'No capo' : 'Capo on fret $capo',
            excludeSemantics: true,
            child: SizedBox(
              width: 62,
              child: Text(
                capo == 0 ? 'No capo' : 'Capo $capo',
                textAlign: TextAlign.center,
                style: PcFonts.style(
                  size: 15,
                  weight: capo > 0 ? FontWeight.w500 : FontWeight.w400,
                  color: capo > 0 ? Pc.accent : Pc.text.withValues(alpha: 0.85),
                ),
              ),
            ),
          ),
          _side(
            'Capo up a fret',
            true,
            capo < ChordLibrary.maxCapo ? () => library.setCapo(capo + 1) : null,
          ),
        ],
      ),
    );
  }
}

class _PlusMinusPainter extends CustomPainter {
  _PlusMinusPainter(this.plus);
  final bool plus;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Pc.text
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final c = size.center(Offset.zero);
    canvas.drawLine(c.translate(-6, 0), c.translate(6, 0), p);
    if (plus) canvas.drawLine(c.translate(0, -6), c.translate(0, 6), p);
  }

  @override
  bool shouldRepaint(_PlusMinusPainter old) => old.plus != plus;
}

/// A horizontal row that keeps its selected item in view.
class _ScrollRow extends StatefulWidget {
  const _ScrollRow({required this.children, required this.selected, required this.itemExtent});

  final List<Widget> children;
  final int selected;
  final double? itemExtent;

  @override
  State<_ScrollRow> createState() => _ScrollRowState();
}

class _ScrollRowState extends State<_ScrollRow> {
  final _keys = <GlobalKey>[];

  @override
  void didUpdateWidget(_ScrollRow old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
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

class _RootKey extends StatelessWidget {
  const _RootKey({required this.root, required this.selected, required this.onTap});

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

class _TypePill extends StatelessWidget {
  const _TypePill({required this.quality, required this.selected, required this.onTap});

  final Quality quality;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: quality.name,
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
                  quality.short,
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

class _Segmented extends StatelessWidget {
  const _Segmented({required this.labels, required this.selected, required this.onSelected});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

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
              label: 'Show ${labels[i].toLowerCase()} on the dots',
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

/// Type a chord name, like F#m7 or Bbmaj7.
Future<void> showFindSheet(BuildContext context, ChordLibrary library) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _FindSheet(library: library),
  );
}

class _FindSheet extends StatefulWidget {
  const _FindSheet({required this.library});

  final ChordLibrary library;

  @override
  State<_FindSheet> createState() => _FindSheetState();
}

class _FindSheetState extends State<_FindSheet> {
  final _text = TextEditingController();
  String? _problem;

  void _submit(String s) {
    if (widget.library.find(s)) {
      Navigator.of(context).pop();
    } else {
      setState(() => _problem = s.trim().isEmpty ? null : 'Try a name like F#m7, Bbmaj7 or Dsus4.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = parseChord(_text.text);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Find a chord', style: PcFonts.display(34)),
              const SizedBox(height: 16),
              TextField(
                controller: _text,
                autofocus: true,
                textInputAction: TextInputAction.search,
                style: PcFonts.style(size: 20),
                cursorColor: Pc.accent,
                onChanged: (_) => setState(() => _problem = null),
                onSubmitted: _submit,
                decoration: InputDecoration(
                  hintText: 'F#m7',
                  hintStyle: PcFonts.style(size: 20, color: Pc.muted),
                  filled: true,
                  fillColor: Pc.background,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: const BorderSide(color: Pc.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: const BorderSide(color: Pc.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: const BorderSide(color: Pc.accent),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _problem ??
                    (preview != null
                        ? '${preview.symbol}, ${preview.spokenName}'
                        : 'Use # for sharp and b for flat.'),
                style: PcFonts.style(size: 14, color: _problem != null ? Pc.accent : Pc.muted),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in const ['Am', 'C', 'G', 'Em', 'F', 'D', 'E7', 'Dm7'])
                    ActionChip(
                      label: Text(s, style: PcFonts.style(size: 15)),
                      shape: const StadiumBorder(side: BorderSide(color: Pc.border)),
                      backgroundColor: Pc.surface,
                      onPressed: () => _submit(s),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchPainter extends CustomPainter {
  const _SearchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final p = Paint()
      ..color = Pc.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(10.5, 10.5), 6.5, p);
    canvas.drawLine(const Offset(15.5, 15.5), const Offset(20, 20), p);
  }

  @override
  bool shouldRepaint(_SearchPainter oldDelegate) => false;
}

class _ArrowHeadPainter extends CustomPainter {
  const _ArrowHeadPainter({required this.left});

  final bool left;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final path = left
        ? (Path()
            ..moveTo(15, 5)
            ..lineTo(8, 12)
            ..lineTo(15, 19))
        : (Path()
            ..moveTo(9, 5)
            ..lineTo(16, 12)
            ..lineTo(9, 19));
    canvas.drawPath(
      path,
      Paint()
        ..color = Pc.text
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ArrowHeadPainter old) => old.left != left;
}
