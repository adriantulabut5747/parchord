import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/mic.dart';
import '../recorder/recorder.dart';
import '../theme/parchord_theme.dart';
import '../widgets/play_button.dart';

/// Recorder: one big red button, a live waveform while you play, and your
/// takes underneath. Everything stays on the phone.
class RecorderScreen extends StatefulWidget {
  const RecorderScreen({super.key, required this.controller});

  final RecorderController controller;

  @override
  State<RecorderScreen> createState() => _RecorderScreenState();
}

class _RecorderScreenState extends State<RecorderScreen> with SingleTickerProviderStateMixin {
  RecorderController get rec => widget.controller;
  late final Ticker _ticker = createTicker(_tick);
  final _progress = ValueNotifier<double>(0);
  final _blink = ValueNotifier<double>(1);
  late final AppLifecycleListener _life = AppLifecycleListener(onPause: _paused);

  @override
  void initState() {
    super.initState();
    rec.addListener(_changed);
    _life;
    _changed();
  }

  void _paused() {
    // A take shouldn't keep running with the screen off.
    rec.stop();
    rec.stopPlaying();
  }

  void _changed() {
    final busy = rec.recording || rec.playingId != null;
    if (busy && !_ticker.isActive) _ticker.start();
    if (!busy && _ticker.isActive) {
      _ticker.stop();
      _blink.value = 1;
    }
    if (mounted) setState(() {});
  }

  void _tick(Duration elapsed) {
    _progress.value = rec.playProgress;
    _blink.value = rec.recording ? 0.55 + 0.45 * math.cos(elapsed.inMilliseconds / 260) : 1;
  }

  Future<void> _toggle() async {
    HapticFeedback.mediumImpact();
    if (rec.recording) {
      await rec.stop();
    } else if (rec.permission == MicPermission.blocked) {
      await rec.source.openSettings();
    } else {
      await rec.record();
    }
  }

  Future<void> _delete(Take take) async {
    final index = await rec.remove(take);
    if (index < 0 || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    final closed = messenger
        .showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: Pc.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Pc.border),
            ),
            content: Text('${take.name} deleted', style: PcFonts.style(size: 14)),
            action: SnackBarAction(
              label: 'Undo',
              textColor: Pc.accent,
              onPressed: () => rec.restore(take, index),
            ),
          ),
        )
        .closed;
    await closed;
    await rec.forget(take);
  }

  @override
  void dispose() {
    rec.removeListener(_changed);
    rec.stop();
    rec.stopPlaying();
    _life.dispose();
    _ticker.dispose();
    _progress.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final deck = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Monitor(rec: rec, blink: _blink, progress: _progress, height: wide ? 230 : 196),
            const SizedBox(height: 12),
            ValueListenableBuilder<double>(
              valueListenable: rec.level,
              builder: (context, level, _) => _LevelMeter(level: rec.recording ? level : 0),
            ),
            const SizedBox(height: 22),
            Center(
              child: GlassPlayButton(
                size: 84,
                record: true,
                playing: rec.recording,
                onTap: _toggle,
                playLabel: 'Start recording',
                stopLabel: 'Stop recording',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _hint(),
              textAlign: TextAlign.center,
              style: PcFonts.style(size: 13, color: Pc.muted, height: 1.35),
            ),
            if (rec.permission != null && rec.permission != MicPermission.granted) ...[
              const SizedBox(height: 14),
              _MicCard(rec: rec, onAllow: _toggle),
            ],
          ],
        );
        final takes = _Takes(rec: rec, progress: _progress, onDelete: _delete);
        if (wide) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(40, 0, 40, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: SingleChildScrollView(child: deck)),
                    const SizedBox(width: 40),
                    Expanded(child: SingleChildScrollView(child: takes)),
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
            children: [deck, const SizedBox(height: 28), takes],
          ),
        );
      },
    );
  }

  String _hint() {
    if (rec.recording) {
      final left = RecorderController.maxSeconds - rec.recordedSeconds;
      return left < 60
          ? 'Stops by itself in ${left.ceil()} seconds.'
          : 'Play anything. Tap again to keep the take.';
    }
    if (rec.state == RecorderState.saving) return 'Saving the take…';
    return 'Tap to record. Takes stay on this phone.';
  }
}

String _clock(double seconds, {bool tenths = false}) {
  final s = seconds.floor();
  final m = s ~/ 60;
  final base = '$m:${(s % 60).toString().padLeft(2, '0')}';
  if (!tenths) return base;
  return '$base.${((seconds - s) * 10).floor()}';
}

/// The studio monitor: a dark glass window with a grid, the REC light, the
/// running time and the waveform drawing itself as you play.
class _Monitor extends StatelessWidget {
  const _Monitor({
    required this.rec,
    required this.blink,
    required this.progress,
    required this.height,
  });

  final RecorderController rec;
  final ValueListenable<double> blink;
  final ValueListenable<double> progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final recording = rec.recording;
    final playing = recording ? null : rec.takes.where((t) => t.id == rec.playingId).firstOrNull;
    return Semantics(
      label: recording
          ? 'Recording, ${_clock(rec.recordedSeconds)}'
          : playing != null
          ? 'Playing ${playing.name}'
          : rec.takes.isEmpty
          ? 'Ready to record'
          : 'Ready to record. ${rec.takes.length} takes saved',
      excludeSemantics: true,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFF101116),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: recording ? const Color(0x66E5483A) : Pc.border),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: ValueListenableBuilder<List<double>>(
                valueListenable: rec.livePeaks,
                builder: (context, peaks, _) => CustomPaint(
                  painter: _WavePainter(peaks: recording ? peaks : const [], live: recording),
                ),
              ),
            ),
            if (playing != null)
              Positioned.fill(
                child: ValueListenableBuilder<double>(
                  valueListenable: progress,
                  builder: (context, p, _) => CustomPaint(painter: _TakePainter(playing.peaks, p)),
                ),
              ),
            Positioned(
              left: 16,
              top: 14,
              child: Row(
                children: [
                  ValueListenableBuilder<double>(
                    valueListenable: blink,
                    builder: (context, b, _) => Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: recording
                            ? Color.lerp(const Color(0xFF5A1C18), const Color(0xFFFF5A48), b)
                            : const Color(0xFF3A2422),
                        boxShadow: recording
                            ? [
                                BoxShadow(
                                  color: const Color(0xFFFF5A48).withValues(alpha: 0.6 * b),
                                  blurRadius: 10,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    playing != null ? 'PLAY  ·  ${playing.name.toUpperCase()}' : 'REC',
                    style: PcFonts.style(
                      size: 12,
                      weight: FontWeight.w600,
                      letterSpacingEm: 0.14,
                      color: recording
                          ? const Color(0xFFFF8A7D)
                          : playing != null
                          ? Pc.accent
                          : Pc.muted,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 16,
              top: 10,
              child: playing != null
                  ? ValueListenableBuilder<double>(
                      valueListenable: progress,
                      builder: (context, p, _) => Text(
                        _clock(p * playing.seconds, tenths: true),
                        style: PcFonts.style(
                          size: 22,
                          weight: FontWeight.w500,
                          letterSpacingEm: -0.02,
                        ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    )
                  : Text(
                      _clock(rec.recordedSeconds, tenths: true),
                      style: PcFonts.style(
                        size: 22,
                        weight: FontWeight.w500,
                        letterSpacingEm: -0.02,
                        color: recording ? Pc.text : Pc.muted,
                      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
            ),
            if (!recording)
              Positioned(
                left: 0,
                right: 0,
                bottom: 16,
                child: Text(
                  rec.state == RecorderState.asking
                      ? 'Waiting for the microphone'
                      : playing != null
                      ? (rec.looping
                            ? 'Looping, ${_clock(playing.seconds)}'
                            : 'Playing, ${_clock(playing.seconds)}')
                      : 'Standing by',
                  textAlign: TextAlign.center,
                  style: PcFonts.style(size: 12, color: Pc.muted, letterSpacingEm: 0.08),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({required this.peaks, required this.live});

  final List<double> peaks;
  final bool live;

  static const _step = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2 + 8;
    final grid = Paint()
      ..color = const Color(0x0DF3F3F1)
      ..strokeWidth = 1;
    for (var x = 24.0; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 44), Offset(x, size.height - 12), grid);
    }
    for (final f in [-0.5, 0.5]) {
      final y = mid + f * (size.height - 72);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    canvas.drawLine(
      Offset(0, mid),
      Offset(size.width, mid),
      Paint()
        ..color = live ? const Color(0x55FF8A7D) : const Color(0x26F3F3F1)
        ..strokeWidth = 1,
    );
    if (peaks.isEmpty) return;
    // Newest on the right, scrolling left.
    final playhead = size.width - 28;
    final count = math.min(peaks.length, (playhead / _step).floor());
    final amp = (size.height - 76) / 2;
    final bar = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final p = peaks[peaks.length - 1 - i];
      final x = playhead - i * _step;
      final h = math.max(1.5, math.pow(p.clamp(0.0, 1.0), 0.6) * amp);
      final age = i / math.max(1, count);
      bar.color = Color.lerp(
        const Color(0xFFFF8A7D),
        const Color(0xFF6B2C2A),
        age,
      )!.withValues(alpha: 1 - age * 0.5);
      canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), bar);
    }
    canvas.drawLine(
      Offset(playhead + 6, 48),
      Offset(playhead + 6, size.height - 16),
      Paint()
        ..color = const Color(0xAAFF5A48)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.peaks != peaks || old.live != live;
}

/// The playing take across the whole window, with a playhead.
class _TakePainter extends CustomPainter {
  _TakePainter(this.peaks, this.progress);

  final List<double> peaks;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    const left = 18.0, right = 18.0;
    final w = size.width - left - right;
    final mid = size.height / 2 + 8;
    final amp = (size.height - 80) / 2;
    final top = peaks.fold<double>(0.05, math.max);
    final step = w / peaks.length;
    final bar = Paint()
      ..strokeWidth = math.max(2, step * 0.5)
      ..strokeCap = StrokeCap.round;
    final head = left + w * progress;
    for (var i = 0; i < peaks.length; i++) {
      final x = left + step * (i + 0.5);
      final h = math.max(1.5, peaks[i] / top * amp);
      bar.color = x <= head ? Pc.accent : const Color(0x40C3CAFF);
      canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), bar);
    }
    canvas.drawLine(
      Offset(head, 46),
      Offset(head, size.height - 14),
      Paint()
        ..color = Pc.text
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(Offset(head, 46), 3, Paint()..color = Pc.text);
  }

  @override
  bool shouldRepaint(_TakePainter old) => old.progress != progress || old.peaks != peaks;
}

/// A horizontal level meter, cool to hot.
class _LevelMeter extends StatelessWidget {
  const _LevelMeter({required this.level});

  final double level;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(height: 10, child: CustomPaint(painter: _LevelPainter(level))),
    );
  }
}

class _LevelPainter extends CustomPainter {
  _LevelPainter(this.level);

  final double level;

  @override
  void paint(Canvas canvas, Size size) {
    const segments = 28;
    const gap = 3.0;
    final w = (size.width - gap * (segments - 1)) / segments;
    // Roughly a dB scale, so quiet playing still moves the meter.
    final db = level <= 0 ? -60 : 20 * math.log(level) / math.ln10;
    final lit = ((db + 54) / 54 * segments).clamp(0, segments).round();
    for (var i = 0; i < segments; i++) {
      final t = i / (segments - 1);
      final on = i < lit;
      final color = t > 0.88
          ? const Color(0xFFFF5A48)
          : t > 0.7
          ? const Color(0xFFFFB35C)
          : Color.lerp(Pc.blue, Pc.accent, t / 0.7)!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * (w + gap), 0, w, size.height),
          const Radius.circular(2),
        ),
        Paint()..color = on ? color : const Color(0x14F3F3F1),
      );
    }
  }

  @override
  bool shouldRepaint(_LevelPainter old) => old.level != level;
}

class _MicCard extends StatelessWidget {
  const _MicCard({required this.rec, required this.onAllow});

  final RecorderController rec;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final blocked = rec.permission == MicPermission.blocked;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Pc.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Pc.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('The recorder needs the microphone', style: PcFonts.style(size: 15)),
          const SizedBox(height: 4),
          Text(
            blocked
                ? 'Turn on the microphone for parchord in settings.'
                : kIsWeb
                ? 'Allow the microphone to record. If your browser blocked it, allow it from the address bar.'
                : 'Allow the microphone to record. Takes never leave your phone.',
            style: PcFonts.style(size: 13, color: Pc.muted, height: 1.35),
          ),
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
              onPressed: onAllow,
              child: Text(blocked ? 'Open settings' : 'Allow microphone'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Takes extends StatelessWidget {
  const _Takes({required this.rec, required this.progress, required this.onDelete});

  final RecorderController rec;
  final ValueListenable<double> progress;
  final void Function(Take) onDelete;

  @override
  Widget build(BuildContext context) {
    final takes = rec.takes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text('Takes', style: PcFonts.display(28)),
            const SizedBox(width: 10),
            if (takes.isNotEmpty)
              Text('${takes.length}', style: PcFonts.style(size: 15, color: Pc.muted)),
          ],
        ),
        const SizedBox(height: 12),
        if (takes.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Pc.border),
            ),
            child: Text(
              'Nothing yet. Record a riff, an idea or a whole song, and it lands here.',
              style: PcFonts.style(size: 14, color: Pc.muted, height: 1.4),
            ),
          )
        else
          for (final take in takes) ...[
            _TakeRow(
              key: ValueKey(take.id),
              take: take,
              rec: rec,
              progress: progress,
              onDelete: () => onDelete(take),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _TakeRow extends StatelessWidget {
  const _TakeRow({
    super.key,
    required this.take,
    required this.rec,
    required this.progress,
    required this.onDelete,
  });

  final Take take;
  final RecorderController rec;
  final ValueListenable<double> progress;
  final VoidCallback onDelete;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
  ];

  /// Short enough for one line on a small phone: a time today, Yesterday,
  /// or the date.
  String get _when {
    final d = take.created;
    final now = rec.now;
    final day = DateTime(d.year, d.month, d.day);
    final today = DateTime(now.year, now.month, now.day);
    final gap = today.difference(day).inDays;
    if (gap == 0) {
      final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
      return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
    }
    if (gap == 1) return 'Yesterday';
    return '${d.day} ${_months[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final playing = rec.playingId == take.id;
    final looping = playing && rec.looping;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
      decoration: BoxDecoration(
        color: playing ? const Color(0x1AC3CAFF) : Pc.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: playing ? Pc.accent.withValues(alpha: 0.5) : Pc.border),
      ),
      child: Row(
        children: [
          _RoundButton(
            tooltip: playing ? 'Stop ${take.name}' : 'Play ${take.name}',
            onTap: () => playing ? rec.stopPlaying() : rec.play(take),
            filled: playing,
            child: CustomPaint(
              size: const Size(14, 14),
              painter: _GlyphPainter(stop: playing),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      flex: 2,
                      child: Text(
                        take.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PcFonts.style(size: 15, weight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 3,
                      child: Text(
                        '${_clock(take.seconds)}  ·  $_when',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PcFonts.style(size: 12, color: Pc.muted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 22,
                  child: ValueListenableBuilder<double>(
                    valueListenable: progress,
                    builder: (context, p, _) => CustomPaint(
                      size: Size.infinite,
                      painter: _MiniWave(take.peaks, playing ? p : -1),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          _RoundButton(
            tooltip: looping ? 'Stop looping ${take.name}' : 'Loop ${take.name}',
            selected: looping,
            onTap: () => playing ? rec.setLooping(!looping) : rec.play(take, loop: true),
            child: CustomPaint(
              size: const Size(18, 18),
              painter: _LoopGlyph(on: looping),
            ),
          ),
          _RoundButton(
            tooltip: 'Delete ${take.name}',
            onTap: onDelete,
            child: const CustomPaint(size: Size(16, 16), painter: _BinGlyph()),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.filled = false,
    this.selected = false,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;
  final bool filled;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        label: tooltip,
        excludeSemantics: true,
        child: InkResponse(
          radius: 24,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: filled ? 40 : 36,
                height: filled ? 40 : 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: filled
                      ? Pc.accent
                      : selected
                      ? const Color(0x33C3CAFF)
                      : Colors.transparent,
                  border: filled ? null : Border.all(color: selected ? Pc.accent : Pc.border),
                ),
                child: Center(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter({required this.stop});

  final bool stop;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = stop ? Pc.onAccent : Pc.text;
    if (stop) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: size.center(Offset.zero), width: 11, height: 11),
          const Radius.circular(2),
        ),
        p,
      );
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(size.width * 0.22, 0)
          ..lineTo(size.width, size.height / 2)
          ..lineTo(size.width * 0.22, size.height)
          ..close(),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.stop != stop;
}

class _LoopGlyph extends CustomPainter {
  _LoopGlyph({required this.on});

  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = on ? Pc.accent : Pc.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final r = Rect.fromLTWH(2, 4, size.width - 4, size.height - 8);
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    final path = Path()..addRRect(rr);
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * 0.86), p);
    // Arrowhead at the gap.
    final t = metric.getTangentForOffset(metric.length * 0.86)!;
    final a = t.position;
    final d = t.vector;
    final n = Offset(-d.dy, d.dx);
    canvas.drawLine(a, a - d * 3.5 + n * 3, p);
    canvas.drawLine(a, a - d * 3.5 - n * 3, p);
  }

  @override
  bool shouldRepaint(_LoopGlyph old) => old.on != on;
}

class _BinGlyph extends CustomPainter {
  const _BinGlyph();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Pc.muted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final w = size.width, h = size.height;
    canvas.drawLine(Offset(w * 0.12, h * 0.24), Offset(w * 0.88, h * 0.24), p);
    canvas.drawLine(Offset(w * 0.38, h * 0.24), Offset(w * 0.42, h * 0.1), p);
    canvas.drawLine(Offset(w * 0.42, h * 0.1), Offset(w * 0.58, h * 0.1), p);
    canvas.drawLine(Offset(w * 0.58, h * 0.1), Offset(w * 0.62, h * 0.24), p);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.22, h * 0.24)
        ..lineTo(w * 0.28, h * 0.92)
        ..lineTo(w * 0.72, h * 0.92)
        ..lineTo(w * 0.78, h * 0.24),
      p,
    );
  }

  @override
  bool shouldRepaint(_BinGlyph old) => false;
}

/// A take's waveform; the played part lights up.
class _MiniWave extends CustomPainter {
  _MiniWave(this.peaks, this.progress);

  final List<double> peaks;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final top = peaks.fold<double>(0.05, math.max);
    final step = size.width / peaks.length;
    final p = Paint()
      ..strokeWidth = math.max(1.5, step * 0.55)
      ..strokeCap = StrokeCap.round;
    final mid = size.height / 2;
    for (var i = 0; i < peaks.length; i++) {
      final x = step * (i + 0.5);
      final h = math.max(1.0, peaks[i] / top * (mid - 1));
      final played = progress >= 0 && x / size.width <= progress;
      p.color = played
          ? Pc.accent
          : progress >= 0
          ? const Color(0x55C3CAFF)
          : const Color(0x66F3F3F1);
      canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), p);
    }
  }

  @override
  bool shouldRepaint(_MiniWave old) => old.progress != progress || old.peaks != peaks;
}
