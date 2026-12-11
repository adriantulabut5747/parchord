import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../audio/mic.dart';
import '../pitch/notes.dart';
import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart';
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
          final noteSize = (h * 0.27).clamp(100.0, 200.0);
          // Everything but the gaps takes about this much height; the gaps
          // shrink to fit what's left.
          final cardAction =
              controller.error != null ||
              (controller.permission != null && controller.permission != MicPermission.granted);
          final fixed = 312 + noteSize * 0.98 + (cardAction ? 56 : 0);
          final k = ((h - fixed) / 108).clamp(0.25, 1.0);
          final meterWidth = (constraints.maxWidth - 40).clamp(240.0, 330.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: h - 24),
              child: Column(
                children: [
                  _TuningChip(controller: controller),
                  SizedBox(height: 18 * k),
                  _BigNote(controller: controller, size: noteSize),
                  _StatusLine(controller: controller),
                  SizedBox(height: 26 * k),
                  _Meter(controller: controller, width: meterWidth),
                  SizedBox(height: 40 * k),
                  _Strings(controller: controller),
                  SizedBox(height: 24 * k),
                  _HumCard(controller: controller),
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
        color: Pc.blueTint,
        shape: const StadiumBorder(side: BorderSide(color: Pc.violetSoft)),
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
                      style: PcFonts.style(size: 14, color: Pc.accent),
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
        ..color = Pc.accent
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
    builder: (context) {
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

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Tuning', style: PcFonts.display(34)),
            ),
            for (final t in Tunings.all)
              option(
                title: t.name,
                subtitle: t.summary,
                selected: !c.chromatic && c.tuning.id == t.id,
                onTap: () => c.setTuning(t),
              ),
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
                child: GradientText(
                  octave,
                  style: PcFonts.style(size: octaveSize, letterSpacingEm: -0.05, height: 1),
                  gradient: Pc.octaveGradient,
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
  const _StatusLine({required this.controller});

  final TunerController controller;

  @override
  Widget build(BuildContext context) {
    final inTune = controller.mood == HumMood.inTune;
    return Text(
      _statusText(controller),
      style: PcFonts.style(size: 17, color: inTune ? Pc.accent : Pc.muted),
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
    final cents = (r != null && c.isHearing) ? r.cents.clamp(-50.0, 50.0) : 0.0;
    final inTune = c.mood == HumMood.inTune;
    final showNeedle = r != null && c.isHearing;

    return Semantics(
      label: 'Tuning meter: ${_statusText(c)}',
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: 102,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 12,
              height: 56,
              child: CustomPaint(painter: _TicksPainter()),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              left: width / 2 + cents * width / 100 - 2,
              top: 0,
              child: AnimatedOpacity(
                opacity: showNeedle ? 1 : 0.25,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  width: 4,
                  height: 80,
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
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final t in const ['Flat', '0', 'Sharp'])
                    Text(t, style: PcFonts.style(size: 13, color: Pc.muted)),
                ],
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
      final h = i == 20 ? 56.0 : (i % 5 == 0 ? 34.0 : 18.0);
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
  const _Strings({required this.controller});

  final TunerController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c.chromatic) {
      return SizedBox(
        height: 50,
        child: Center(
          child: Text('Play any note', style: PcFonts.style(size: 15, color: Pc.muted)),
        ),
      );
    }
    final strings = c.tuning.strings;
    return Semantics(
      container: true,
      label: c.pinnedString == null
          ? 'Strings, picked automatically'
          : 'Strings, tuning ${strings[c.pinnedString!].label}',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (var i = 0; i < strings.length; i++)
            _StringButton(
              note: strings[i],
              on: i == c.activeString,
              pinned: i == c.pinnedString,
              onTap: () => c.pickString(i),
            ),
        ],
      ),
    );
  }
}

class _StringButton extends StatelessWidget {
  const _StringButton({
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
        color: on ? Pc.text : Colors.transparent,
        shape: CircleBorder(side: BorderSide(color: on ? Pc.text : Pc.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 50,
            child: Center(
              child: Text.rich(
                TextSpan(
                  text: note.name,
                  style: PcFonts.style(
                    size: 17,
                    weight: FontWeight.w500,
                    letterSpacingEm: -0.02,
                    color: ink,
                  ),
                  children: [
                    TextSpan(
                      text: '${note.octave}',
                      style: PcFonts.style(size: 11, color: ink.withValues(alpha: 0.6)),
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
          title = 'Hum is listening';
          line = 'Tighten $label slowly, then pluck again.';
        case HumMood.sharp:
          title = 'Hum is listening';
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
