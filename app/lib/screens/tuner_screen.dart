import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../audio/mic.dart';
import '../pitch/notes.dart';
import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart';
import '../widgets/headstock.dart';
import '../widgets/hum.dart';

/// The tuner: a huge note, a tick meter with a glowing needle, the six
/// strings and Hum reacting live.
class TunerScreen extends StatelessWidget {
  const TunerScreen({super.key, required this.controller});

  final TunerController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          // Scale the big pieces down on short phones.
          final h = constraints.maxHeight;
          final short = h < 600;
          final noteSize = (h * 0.25).clamp(96.0, 190.0);
          final rowGap = short ? 44.0 : 50.0;
          final cardAction =
              controller.error != null ||
              (controller.permission != null && controller.permission != MicPermission.granted);
          // On short phones Hum moves up beside the status line, and the card
          // only shows when it has a button.
          final showCard = !short || cardAction;
          // Everything but the gaps takes about this much height; the gaps
          // shrink to fit what's left.
          final fixed =
              44 +
              noteSize * 0.98 +
              (short ? 40 : 24) +
              104 +
              (HeadstockPicker.button / 2 + rowGap * 2 + 48) +
              (showCard ? 68 + (cardAction ? 56 : 0) : 0);
          final k = ((h - 24 - fixed) / 100).clamp(0.2, 1.0);
          final meterWidth = (constraints.maxWidth - 40).clamp(240.0, 330.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: h - 24),
              child: Column(
                children: [
                  _TuningChip(controller: controller),
                  SizedBox(height: 14 * k),
                  _BigNote(controller: controller, size: noteSize),
                  _StatusLine(controller: controller, withHum: !showCard),
                  SizedBox(height: 22 * k),
                  _Meter(controller: controller, width: meterWidth),
                  SizedBox(height: 30 * k),
                  _Strings(controller: controller, rowGap: rowGap),
                  if (showCard) ...[SizedBox(height: 18 * k), _HumCard(controller: controller)],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

String _statusText(TunerController c) {
  if (c.permission != null && c.permission != MicPermission.granted) {
    return 'Microphone is off';
  }
  if (c.error != null) return "Can't hear the microphone";
  final r = c.reading;
  if (r == null || !c.isHearing) return 'Pluck a string';
  final mag = r.cents.abs().round();
  if (c.mood == HumMood.inTune) return 'In tune';
  final flat = r.cents < 0;
  if (mag > 50) return flat ? 'Very flat, tighten' : 'Very sharp, loosen';
  return flat ? '$mag cents flat, tighten a little' : '$mag cents sharp, loosen a little';
}

class _TuningChip extends StatelessWidget {
  const _TuningChip({required this.controller});

  final TunerController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final label = c.chromatic ? 'Chromatic · any note' : '${c.tuning.name} · ${c.tuning.summary}';
    return Semantics(
      button: true,
      label: 'Tuning: $label. Change tuning',
      excludeSemantics: true,
      child: Material(
        color: Pc.surface,
        shape: const StadiumBorder(side: BorderSide(color: Color(0x33F3F3F1))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showTuningSheet(context, c),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PcFonts.style(size: 14, color: Pc.text),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const CustomPaint(size: Size(12, 12), painter: _ChevronPainter()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      Path()
        ..moveTo(6, 9)
        ..lineTo(12, 15)
        ..lineTo(18, 9),
      Paint()
        ..color = Pc.muted
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter oldDelegate) => false;
}

/// Lets the player pick a tuning, or chromatic mode for any note.
Future<void> showTuningSheet(BuildContext context, TunerController c) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.86),
    builder: (context) {
      Widget heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 4),
        child: Text(text, style: PcFonts.style(size: 13, color: Pc.muted)),
      );
      Widget option({
        required String title,
        required String subtitle,
        required bool selected,
        required VoidCallback onTap,
      }) {
        return ListTile(
          minTileHeight: 60,
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          title: Text(title, style: PcFonts.style(size: 17)),
          subtitle: Text(subtitle, style: PcFonts.style(size: 14, color: Pc.muted)),
          trailing: selected ? const Icon(Icons.check_rounded, color: Pc.accent) : null,
          selected: selected,
          onTap: () {
            onTap();
            Navigator.of(context).pop();
          },
        );
      }

      Widget tuning(Tuning t) => option(
        title: t.name,
        subtitle: t.summary,
        selected: !c.chromatic && c.tuning.id == t.id,
        onTap: () => c.setTuning(t),
      );

      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text('Tuning', style: PcFonts.display(34)),
            ),
            heading('Standard and lowered'),
            for (final t in Tunings.everyday) tuning(t),
            heading('Open and modal'),
            for (final t in Tunings.open) tuning(t),
            heading('Anything else'),
            option(
              title: 'Chromatic',
              subtitle: 'Any note, for other instruments too',
              selected: c.chromatic,
              onTap: () => c.setChromatic(true),
            ),
            const SizedBox(height: 12),
          ],
        ),
      );
    },
  );
}

class _BigNote extends StatelessWidget {
  const _BigNote({required this.controller, required this.size});

  final TunerController controller;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final r = c.reading;
    Note? note = r?.note;
    if (note == null && !c.chromatic) note = c.tuning.strings[c.activeString];
    final dim = r == null || !c.isHearing;
    final name = note?.name ?? '–';
    final octave = note == null ? '' : '${note.octave}';
    final octaveSize = size * 0.23;

    return Semantics(
      liveRegion: true,
      label: note == null ? 'No note' : 'Note ${note.label}',
      excludeSemantics: true,
      child: AnimatedOpacity(
        opacity: dim ? 0.35 : 1,
        duration: const Duration(milliseconds: 200),
        child: SizedBox(
          height: size * 0.98,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: PcFonts.display(size),
                textHeightBehavior: const TextHeightBehavior(applyHeightToFirstAscent: false),
              ),
              Padding(
                padding: EdgeInsets.only(top: size * 0.11, left: 4),
                child: Text(
                  octave,
                  style: PcFonts.style(
                    size: octaveSize,
                    letterSpacingEm: -0.05,
                    height: 1,
                    color: Pc.accent.withValues(alpha: 0.75),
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

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.controller, this.withHum = false});

  final TunerController controller;
  final bool withHum;

  @override
  Widget build(BuildContext context) {
    final inTune = controller.mood == HumMood.inTune;
    final text = Text(
      _statusText(controller),
      style: PcFonts.style(size: 17, color: inTune ? Pc.accent : Pc.muted),
    );
    if (!withHum) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Hum(mood: controller.mood, size: 36),
        const SizedBox(width: 8),
        Flexible(child: text),
      ],
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({required this.controller, required this.width});

  final TunerController controller;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final r = c.reading;
    final showNeedle = r != null && c.isHearing;
    final cents = showNeedle ? r.cents.clamp(-50.0, 50.0) : 0.0;
    final inTune = c.mood == HumMood.inTune;
    final readout = PcFonts.style(
      size: 13,
      color: Pc.muted,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

    String centsText() {
      // A dash, like the Hz readout: "±0" before any string is heard read
      // as if the tuner had measured one in tune.
      if (!showNeedle) return '\u2013 cents';
      final v = r.cents.round();
      if (v == 0) return '±0 cents';
      return v > 0 ? '+$v cents' : '\u2212${-v} cents';
    }

    return Semantics(
      label: 'Tuning meter: ${_statusText(c)}',
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: 104,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: AnimatedOpacity(
                opacity: showNeedle ? 1 : 0.5,
                duration: const Duration(milliseconds: 200),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(centsText(), style: readout.copyWith(color: inTune ? Pc.accent : null)),
                    Text(
                      showNeedle ? '${r.frequency.toStringAsFixed(1)} Hz' : '\u2013 Hz',
                      style: readout,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 30,
              height: 46,
              child: CustomPaint(painter: _TicksPainter()),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              left: width / 2 + cents * width / 100 - 2,
              top: 22,
              child: AnimatedOpacity(
                opacity: showNeedle ? 1 : 0.25,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  width: 4,
                  height: 62,
                  decoration: BoxDecoration(
                    color: inTune ? Pc.accent : Pc.text,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: inTune ? const Color(0xE6C3CAFF) : const Color(0xE63446F0),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            for (final (v, label) in const [
              (-50, '\u221250'),
              (-25, '\u221225'),
              (0, '0'),
              (25, '+25'),
              (50, '+50'),
            ])
              Positioned(
                left: (width / 2 + v * width / 100 - 30).clamp(0.0, width - 60),
                width: 60,
                bottom: 0,
                child: Text(
                  label,
                  textAlign: v == -50
                      ? TextAlign.left
                      : v == 50
                      ? TextAlign.right
                      : TextAlign.center,
                  style: readout.copyWith(
                    fontSize: 12,
                    color: v == 0 ? Pc.text.withValues(alpha: 0.7) : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TicksPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const count = 41;
    final step = (size.width - 2) / (count - 1);
    for (var i = 0; i < count; i++) {
      final d = (i - 20).abs();
      final h = i == 20 ? 46.0 : (i % 5 == 0 ? 28.0 : 14.0);
      final color = d <= 1
          ? Pc.accent
          : (i % 5 == 0 ? const Color(0x73F3F3F1) : const Color(0x2EF3F3F1));
      final x = i * step;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - h) / 2, 2, h),
          const Radius.circular(1),
        ),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_TicksPainter oldDelegate) => false;
}

class _Strings extends StatelessWidget {
  const _Strings({required this.controller, required this.rowGap});

  final TunerController controller;
  final double rowGap;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final picker = HeadstockPicker(
      strings: c.tuning.strings,
      active: c.chromatic ? -1 : c.activeString,
      pinned: c.chromatic ? null : c.pinnedString,
      onPick: c.pickString,
      rowGap: rowGap,
    );
    if (!c.chromatic) return picker;
    return Stack(
      alignment: Alignment.center,
      children: [
        ExcludeSemantics(
          child: IgnorePointer(child: Opacity(opacity: 0.25, child: picker)),
        ),
        Text('Play any note', style: PcFonts.style(size: 15, color: Pc.muted)),
      ],
    );
  }
}

class _HumCard extends StatelessWidget {
  const _HumCard({required this.controller});

  final TunerController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final r = c.reading;
    String title;
    String line;
    String? action;

    if (c.permission != null && c.permission != MicPermission.granted) {
      title = 'Hum needs to hear you';
      line = c.permission == MicPermission.blocked
          ? 'Turn on the microphone for parchord in settings.'
          : kIsWeb
          ? 'Allow the microphone so parchord can hear your strings. If your browser blocked it, allow it from the address bar.'
          : 'Allow the microphone so parchord can hear your strings. Sound stays on your phone.';
      action = c.permission == MicPermission.blocked ? 'Open settings' : 'Allow microphone';
    } else if (c.error != null) {
      title = "Hum can't hear anything";
      line = 'Another app may be using the microphone.';
      action = 'Try again';
    } else {
      final label = r?.note.label ?? '';
      switch (c.mood) {
        case HumMood.inTune:
          title = 'Hum is happy';
          line = c.chromatic ? '$label is in tune.' : '$label is in tune. Try the next string.';
        case HumMood.flat:
          title = 'Hum hears it flat';
          line = 'Tighten $label slowly, then pluck again.';
        case HumMood.sharp:
          title = 'Hum hears it sharp';
          line = 'Loosen $label slowly, then pluck again.';
        case HumMood.listening:
          title = 'Hum is listening';
          line = c.pinnedString != null
              ? 'Pluck ${c.tuning.strings[c.pinnedString!].label} and let it ring.'
              : 'Pluck any string and let it ring.';
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Pc.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Pc.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Hum(mood: c.mood, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: PcFonts.style(size: 15, height: 1.35)),
                      Text(line, style: PcFonts.style(size: 14, color: Pc.muted, height: 1.35)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Pc.text,
                  foregroundColor: Pc.onAccent,
                  shape: const StadiumBorder(),
                  textStyle: PcFonts.style(size: 15, weight: FontWeight.w500),
                ),
                onPressed: c.error != null ? c.start : c.allowMicrophone,
                child: Text(action),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
