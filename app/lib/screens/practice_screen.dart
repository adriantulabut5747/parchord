import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../practice/practice_log.dart';
import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart' show HumMood;
import '../widgets/hum.dart';
import '../widgets/play_button.dart';
import '../widgets/practice_record.dart';

/// Practice: start a session and the record turns; the ring fills toward
/// today's goal. Streaks, the week and the last twelve weeks underneath,
/// with Hum keeping you company.
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key, required this.log});

  final PracticeLog log;

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> with SingleTickerProviderStateMixin {
  PracticeLog get log => widget.log;
  late final Ticker _ticker = createTicker(_tick);
  final _turn = ValueNotifier<double>(0);
  final _breath = ValueNotifier<double>(0);
  final _record = RecordCaches();
  Duration _last = Duration.zero;
  double _speed = 0; // turns a second; eases up to 33⅓ rpm and back down
  int _shownSecond = -1;

  static const _rpm = 100 / 3;

  @override
  void initState() {
    super.initState();
    log.addListener(_changed);
    _changed();
  }

  void _changed() {
    if ((log.running || _speed > 0) && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    if (mounted) setState(() {});
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    final target = log.running ? _rpm / 60 : 0.0;
    // A platter takes a moment to spin up and to stop.
    _speed += (target - _speed) * (1 - math.exp(-dt * 2.4));
    if (!log.running && _speed < 0.004) {
      _speed = 0;
      _ticker.stop();
    }
    _turn.value = (_turn.value + _speed * dt) % 1;
    _breath.value = log.running ? 0.5 + 0.5 * math.sin(elapsed.inMilliseconds / 700) : 0;
    final second = log.sessionSeconds;
    if (second != _shownSecond) {
      _shownSecond = second;
      setState(() {});
    }
  }

  void _toggle() {
    HapticFeedback.mediumImpact();
    log.toggle();
  }

  @override
  void dispose() {
    log.removeListener(_changed);
    _ticker.dispose();
    _record.dispose();
    _turn.dispose();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final recordSize = wide
            ? (c.maxHeight * 0.56).clamp(240.0, 340.0)
            : (c.maxWidth * 0.68).clamp(200.0, 280.0).toDouble();
        final main = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _HumLine(log: log),
            const SizedBox(height: 18),
            Semantics(
              label:
                  'Today ${formatPractice(log.todaySeconds)} of a ${log.goalMinutes} minute goal',
              excludeSemantics: true,
              child: SizedBox.square(
                dimension: recordSize,
                child: CustomPaint(
                  painter: PracticeRecordPainter(
                    progress: log.todayProgress,
                    turn: _turn,
                    glow: _breath,
                    caches: _record,
                    pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _Clock(log: log),
            const SizedBox(height: 16),
            GlassPlayButton(
              size: 76,
              playing: log.running,
              onTap: _toggle,
              playLabel: 'Start practising',
              stopLabel: 'Stop practising',
            ),
          ],
        );
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Stats(log: log),
            const SizedBox(height: 22),
            _Label('This week'),
            const SizedBox(height: 10),
            _Week(log: log),
            const SizedBox(height: 22),
            _Label('Last twelve weeks'),
            const SizedBox(height: 10),
            _Weeks(log: log),
            const SizedBox(height: 22),
            _Goal(log: log),
          ],
        );
        if (wide) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(40, 0, 40, 16),
                child: Row(
                  children: [
                    Expanded(child: Center(child: main)),
                    const SizedBox(width: 48),
                    Expanded(child: SingleChildScrollView(child: details)),
                  ],
                ),
              ),
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [main, const SizedBox(height: 28), details],
          ),
        );
      },
    );
  }
}

class _HumLine extends StatelessWidget {
  const _HumLine({required this.log});

  final PracticeLog log;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Hum(mood: log.running || log.goalMet ? HumMood.inTune : HumMood.listening, size: 52),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: Pc.surface,
              border: Border.all(color: Pc.border),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              layoutBuilder: (current, previous) =>
                  Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
              child: Text(
                log.humLine,
                key: ValueKey(log.humLine),
                style: PcFonts.style(size: 14, height: 1.35),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The running session as a clock, or today's total when nothing runs.
class _Clock extends StatelessWidget {
  const _Clock({required this.log});

  final PracticeLog log;

  @override
  Widget build(BuildContext context) {
    final String big, small;
    if (log.running) {
      final s = log.sessionSeconds;
      final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
      big = h > 0
          ? '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}'
          : '$m:${sec.toString().padLeft(2, '0')}';
      small = 'this session  ·  ${formatPractice(log.todaySeconds)} today';
    } else {
      final m = log.todaySeconds ~/ 60;
      big = '$m';
      small = 'of ${log.goalMinutes} minutes today';
    }
    return Semantics(
      liveRegion: false,
      child: Column(
        children: [
          Text(
            big,
            style: PcFonts.display(52).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(height: 4),
          Text(small, style: PcFonts.style(size: 14, color: Pc.muted)),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: PcFonts.style(size: 13, color: Pc.muted, letterSpacingEm: 0.02));
}

class _Stats extends StatelessWidget {
  const _Stats({required this.log});

  final PracticeLog log;

  @override
  Widget build(BuildContext context) {
    String days(int n) => n == 1 ? '1 day' : '$n days';
    Widget stat(String label, String value, {bool lit = false}) => Expanded(
      child: Semantics(
        label: '$label $value',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          decoration: BoxDecoration(
            color: lit ? const Color(0x1FC3CAFF) : Pc.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: lit ? Pc.accent.withValues(alpha: 0.6) : Pc.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: PcFonts.style(size: 12, color: lit ? Pc.accent : Pc.muted)),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: PcFonts.style(size: 20, weight: FontWeight.w500, letterSpacingEm: -0.03),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        stat('Streak', days(log.streak), lit: log.streak > 0),
        const SizedBox(width: 8),
        stat('Best', days(log.bestStreak)),
        const SizedBox(width: 8),
        stat('All time', formatPractice(log.totalSeconds)),
      ],
    );
  }
}

/// Seven days as level meters, like the lights on a mixing desk.
class _Week extends StatelessWidget {
  const _Week({required this.log});

  final PracticeLog log;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final days = log.lastDays(7);
    final goal = log.goalMinutes * 60;
    return SizedBox(
      height: 108,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, d) in days.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                label: '${_letters[d.day.weekday - 1]}, ${formatPractice(d.seconds)}',
                excludeSemantics: true,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _MeterPainter(
                          level: (d.seconds / goal).clamp(0.0, 1.0),
                          met: d.seconds >= goal,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _letters[d.day.weekday - 1],
                      style: PcFonts.style(
                        size: 12,
                        weight: i == 6 ? FontWeight.w600 : FontWeight.w400,
                        color: i == 6 ? Pc.text : Pc.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MeterPainter extends CustomPainter {
  _MeterPainter({required this.level, required this.met});

  final double level;
  final bool met;

  @override
  void paint(Canvas canvas, Size size) {
    const segments = 10;
    const gap = 3.0;
    final h = (size.height - gap * (segments - 1)) / segments;
    final lit = (level * segments).ceil();
    for (var i = 0; i < segments; i++) {
      final y = size.height - (i + 1) * h - i * gap;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.18, y, size.width * 0.64, h),
        const Radius.circular(2),
      );
      final on = i < lit && level > 0;
      final color = !on
          ? const Color(0x14F3F3F1)
          : met
          ? Color.lerp(Pc.accent, Pc.violet, i / segments)!
          : Color.lerp(const Color(0xFF3446F0), const Color(0xFF7D86FF), i / segments)!;
      if (on && met) {
        canvas.drawRRect(
          r.inflate(1.5),
          Paint()
            ..color = color.withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
      }
      canvas.drawRRect(r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_MeterPainter old) => old.level != level || old.met != met;
}

/// Twelve weeks as a grid of dots, brighter for longer days.
class _Weeks extends StatelessWidget {
  const _Weeks({required this.log});

  final PracticeLog log;

  @override
  Widget build(BuildContext context) {
    final today = log.now;
    // Columns are weeks starting Monday; the last column is this week.
    final monday = DateTime(today.year, today.month, today.day - (today.weekday - 1));
    final first = DateTime(monday.year, monday.month, monday.day - 7 * 11);
    final goal = log.goalMinutes * 60;
    return LayoutBuilder(
      builder: (context, c) {
        const cols = 12;
        final cell = math.min(22.0, (c.maxWidth - (cols - 1) * 5) / cols);
        final played = [
          for (var i = 0; i < 84; i++) DateTime(first.year, first.month, first.day + i),
        ].where((d) => !d.isAfter(today) && log.secondsOn(d) > 0).length;
        return Semantics(
          label: 'Played on $played of the last 84 days',
          excludeSemantics: true,
          child: Column(
            children: [
              for (var row = 0; row < 7; row++)
                Padding(
                  padding: EdgeInsets.only(top: row == 0 ? 0 : 5),
                  child: Row(
                    children: [
                      for (var col = 0; col < cols; col++) ...[
                        if (col > 0) const SizedBox(width: 5),
                        () {
                          final d = DateTime(first.year, first.month, first.day + col * 7 + row);
                          if (d.isAfter(today)) return SizedBox.square(dimension: cell);
                          final s = log.secondsOn(d);
                          final t = (s / goal).clamp(0.0, 1.0);
                          final isToday = PracticeLog.keyOf(d) == PracticeLog.keyOf(today);
                          return Container(
                            width: cell,
                            height: cell,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(cell * 0.3),
                              color: s == 0
                                  ? const Color(0x10F3F3F1)
                                  : Color.lerp(const Color(0x553446F0), Pc.accent, t),
                              border: isToday ? Border.all(color: Pc.text, width: 1.2) : null,
                            ),
                          );
                        }(),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Goal extends StatelessWidget {
  const _Goal({required this.log});

  final PracticeLog log;

  @override
  Widget build(BuildContext context) {
    Widget side(String tooltip, String glyph, int delta) => Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: InkResponse(
          radius: 24,
          onTap: () {
            HapticFeedback.selectionClick();
            log.setGoal(log.goalMinutes + delta);
          },
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Text(glyph, style: PcFonts.style(size: 20))),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(
        color: Pc.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Pc.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daily goal', style: PcFonts.style(size: 15)),
                const SizedBox(height: 2),
                Text(
                  'A day counts toward the streak after five minutes.',
                  style: PcFonts.style(size: 12, color: Pc.muted, height: 1.3),
                ),
              ],
            ),
          ),
          side('Shorter goal', '−', -5),
          Semantics(
            label: 'Goal ${log.goalMinutes} minutes',
            excludeSemantics: true,
            child: SizedBox(
              width: 58,
              child: Text(
                '${log.goalMinutes} min',
                textAlign: TextAlign.center,
                style: PcFonts.style(size: 15, weight: FontWeight.w500),
              ),
            ),
          ),
          side('Longer goal', '+', 5),
        ],
      ),
    );
  }
}
