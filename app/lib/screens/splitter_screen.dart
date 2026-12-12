import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../splitter/splitter_controller.dart';
import '../splitter/splitter_engine.dart';
import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart' show HumMood;
import '../widgets/chrome.dart';
import '../widgets/hum.dart';
import '../widgets/play_button.dart';

/// Splitter: pulls a song apart into drums, bass, vocals and the rest, on the
/// phone, then mixes them back so you can play along with any part gone.
///
/// [controller] is null on the web preview, which shows a note instead: the
/// model is too big for a browser.
class SplitterScreen extends StatefulWidget {
  const SplitterScreen({super.key, required this.controller});

  final SplitterController? controller;

  @override
  State<SplitterScreen> createState() => _SplitterScreenState();
}

class _SplitterScreenState extends State<SplitterScreen> {
  Timer? _poll;

  SplitterController? get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c?.addListener(_changed);
    _changed();
  }

  void _changed() {
    final playing = c?.playing ?? false;
    if (playing && _poll == null) {
      _poll = Timer.periodic(const Duration(milliseconds: 200), (_) => c?.refreshPosition());
    } else if (!playing && _poll != null) {
      _poll?.cancel();
      _poll = null;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _poll?.cancel();
    c?.removeListener(_changed);
    // Leaving the screen stops the music; a split keeps running.
    if (c?.playing ?? false) unawaited(c!.togglePlay());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = this.c;
    final Widget body;
    if (c == null) {
      body = const _AppOnly();
    } else if (!c.loaded) {
      body = const SizedBox.shrink();
    } else if (c.open != null) {
      body = _Mixer(c: c);
    } else if (c.model != ModelState.ready) {
      body = _ModelSetup(c: c);
    } else {
      body = _Songs(c: c);
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      child: KeyedSubtree(key: ValueKey(body.runtimeType), child: body),
    );
  }
}

/// A column that sits in the middle of the screen, scrolling when it must.
class _Page extends StatelessWidget {
  const _Page({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title, this.line);

  final String title;
  final String line;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Column(
        children: [
          Text(title, textAlign: TextAlign.center, style: PcFonts.display(30)),
          const SizedBox(height: 8),
          Text(
            line,
            textAlign: TextAlign.center,
            style: PcFonts.style(size: 15, color: Pc.muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// The web preview's note.
class _AppOnly extends StatelessWidget {
  const _AppOnly();

  @override
  Widget build(BuildContext context) {
    return const _Page(
      children: [
        SizedBox(height: 12),
        Center(child: Hum(size: 150)),
        SizedBox(height: 20),
        _Title(
          'The splitter lives in the app',
          'Splitting a song needs a 166 MB model that runs on your phone, so it '
              'works in the Android app only. Songs are split on the phone and never uploaded.',
        ),
      ],
    );
  }
}

/// Hum inside a ring that fills as work goes on.
class _ProgressHum extends StatelessWidget {
  const _ProgressHum({required this.progress});

  final double? progress;
  static const size = 190.0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: progress ?? 0),
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOut,
                builder: (context, p, _) => CustomPaint(painter: _RingPainter(p)),
              ),
            ),
            const Hum(size: size * 0.66),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 4;
    final center = size.center(Offset.zero);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Pc.border,
    );
    if (progress <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress.clamp(0, 1),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          colors: [Pc.blue, Pc.violet, Pc.accent, Pc.blue],
          transform: GradientRotation(-math.pi / 2),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

/// Each part keeps its colour everywhere: lanes, faders and buttons.
Color _colour(Stem s) => switch (s) {
  Stem.drums => const Color(0xFFFFC56B),
  Stem.bass => const Color(0xFF6FD6C8),
  Stem.other => Pc.violet,
  Stem.vocals => const Color(0xFFFF8A7D),
};

// Guitar first: it's what most people here play along with.
const _order = [Stem.other, Stem.vocals, Stem.bass, Stem.drums];

String _mb(int bytes) => '${(bytes / 1e6).round()} MB';

String _time(double seconds) {
  final s = seconds.isFinite ? seconds.floor().clamp(0, 359999) : 0;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Getting the model onto the phone.
class _ModelSetup extends StatelessWidget {
  const _ModelSetup({required this.c});

  final SplitterController c;

  @override
  Widget build(BuildContext context) {
    final downloading = c.model == ModelState.downloading || c.model == ModelState.checking;
    final resume = !downloading && c.received > 0;
    return _Page(
      children: [
        const SizedBox(height: 8),
        if (downloading)
          _ProgressHum(progress: c.total == 0 ? null : c.received / c.total)
        else
          const Center(child: Hum(size: 150)),
        const SizedBox(height: 22),
        if (c.model == ModelState.checking)
          const _Title('Checking the download', 'Making sure the model arrived whole.')
        else if (downloading)
          _Title(
            'Downloading the model',
            '${_mb(c.received)} of ${_mb(c.total)}. You can keep using the app; '
                'stay on this screen until it finishes.',
          )
        else
          const _Title(
            'Split any song into its parts',
            'Pull apart the drums, bass, vocals and the rest, right on your phone. '
                'First it needs its model, a one-time download. After that it works offline, '
                'and your songs are never uploaded.',
          ),
        const SizedBox(height: 24),
        if (c.modelError != null) ...[
          _Note(text: c.modelError!, warn: true),
          const SizedBox(height: 16),
        ],
        if (downloading)
          Center(
            child: _Pill(
              label: 'Stop the download',
              onTap: c.model == ModelState.checking ? null : c.cancelDownload,
            ),
          )
        else ...[
          Center(
            child: ArrowPillButton(
              label: resume ? 'Resume download' : 'Get the model',
              onPressed: c.download,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '${_mb(SplitterController.modelBytes)}, best on Wi-Fi. The model is HT-Demucs, '
            'an open model from Meta, downloaded from Hugging Face.',
            textAlign: TextAlign.center,
            style: PcFonts.style(size: 13, color: Pc.muted, height: 1.4),
          ),
        ],
      ],
    );
  }
}

/// Splitting, and the songs already split.
class _Songs extends StatelessWidget {
  const _Songs({required this.c});

  final SplitterController c;

  static String _stage(String stage) => switch (stage) {
    'reading' => 'Reading the song',
    _ => 'Pulling the parts apart',
  };

  @override
  Widget build(BuildContext context) {
    return _Page(
      children: [
        const SizedBox(height: 4),
        if (c.splitting) ...[
          _ProgressHum(progress: c.jobProgress),
          const SizedBox(height: 20),
          _Title(
            '${_stage(c.jobStage)}, ${(c.jobProgress * 100).floor()}%',
            'Splitting ${c.jobTitle}. It takes a few minutes, and keeps going '
                'if you leave the app.',
          ),
          const SizedBox(height: 18),
          Center(
            child: _Pill(label: 'Stop splitting', onTap: c.cancelSplit),
          ),
        ] else ...[
          Center(child: Hum(size: 130, mood: c.songs.isEmpty ? HumMood.listening : HumMood.inTune)),
          const SizedBox(height: 18),
          _Title(
            c.songs.isEmpty ? 'Split your first song' : 'Split another song',
            'Pick a song on your phone. You get its drums, bass, vocals and '
            'everything else, to mix as you like.',
          ),
          const SizedBox(height: 20),
          Center(
            child: ArrowPillButton(label: 'Pick a song', onPressed: c.pickAndSplit),
          ),
        ],
        if (c.splitError != null) ...[
          const SizedBox(height: 18),
          _Note(text: c.splitError!, warn: true, onClose: c.dismissError),
        ],
        if (c.songs.isNotEmpty) ...[
          const SizedBox(height: 30),
          Text('Your songs', style: PcFonts.style(size: 13, color: Pc.muted)),
          const SizedBox(height: 6),
          for (final song in c.songs) _SongRow(song: song, c: c),
        ],
        const SizedBox(height: 28),
        _ModelFooter(c: c),
      ],
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({required this.song, required this.c});

  final SplitSong song;
  final SplitterController c;

  @override
  Widget build(BuildContext context) {
    final detail = song.bytes > 0
        ? '${_time(song.seconds)}, ${_mb(song.bytes)}'
        : _time(song.seconds);
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Pc.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Open ${song.title}, $detail',
              excludeSemantics: true,
              child: InkWell(
                onTap: () => c.openSong(song),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 56,
                        height: 36,
                        child: CustomPaint(
                          painter: _LanesPainter(
                            peaks: song.peaks,
                            order: _order,
                            heard: const [1, 1, 1, 1],
                            fraction: 0,
                            mini: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: PcFonts.style(size: 17),
                            ),
                            const SizedBox(height: 2),
                            Text(detail, style: PcFonts.style(size: 13, color: Pc.muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Delete ${song.title}',
            onPressed: () => _confirmDelete(context),
            icon: const CustomPaint(size: Size(20, 20), painter: _BinPainter()),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Pc.surface,
        title: Text('Delete ${song.title}?', style: PcFonts.style(size: 19)),
        content: Text(
          'Its stems are removed from the phone. The song you picked stays where it was.',
          style: PcFonts.style(size: 15, color: Pc.muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Keep', style: PcFonts.style(size: 15, color: Pc.text)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: PcFonts.style(size: 15, color: const Color(0xFFFF8A7D))),
          ),
        ],
      ),
    );
    if (ok ?? false) await c.deleteSong(song);
  }
}

class _ModelFooter extends StatelessWidget {
  const _ModelFooter({required this.c});

  final SplitterController c;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Model on the phone, ${_mb(c.total)}. Splits run offline.',
            style: PcFonts.style(size: 13, color: Pc.muted),
          ),
        ),
        TextButton(
          onPressed: c.splitting ? null : () => _confirmRemove(context),
          child: Text(
            'Remove',
            style: PcFonts.style(size: 13, color: c.splitting ? Pc.muted : Pc.accent),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmRemove(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Pc.surface,
        title: Text('Remove the model?', style: PcFonts.style(size: 19)),
        content: Text(
          'It frees ${_mb(c.total)}. Songs you have split stay and still play; '
          'splitting a new one needs the download again.',
          style: PcFonts.style(size: 15, color: Pc.muted, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Keep', style: PcFonts.style(size: 15, color: Pc.text)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Remove', style: PcFonts.style(size: 15, color: const Color(0xFFFF8A7D))),
          ),
        ],
      ),
    );
    if (ok ?? false) await c.deleteModel();
  }
}

/// The open song: a transport and a small mixing desk, one fader per part.
class _Mixer extends StatelessWidget {
  const _Mixer({required this.c});

  final SplitterController c;

  @override
  Widget build(BuildContext context) {
    final song = c.open!;
    final f = c.frames == 0 ? 0.0 : c.position / c.frames;
    final looping = c.loopStart != null && c.loopEnd != null;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      song.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: PcFonts.display(26),
                    ),
                  ),
                  TextButton(
                    onPressed: c.closeSong,
                    child: Text('All songs', style: PcFonts.style(size: 15, color: Pc.accent)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Lanes(c: c, fraction: f),
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    width: 52,
                    child: Text(
                      _time(c.positionSeconds),
                      style: PcFonts.style(
                        size: 13,
                        color: Pc.muted,
                      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: _LoopChip(
                        label: looping
                            ? 'Stop loop ${_time(c.loopStart! / 44100)} to ${_time(c.loopEnd! / 44100)}'
                            : c.loopStart != null
                            ? 'Tap at the loop\'s end'
                            : 'Loop from here',
                        active: c.loopStart != null,
                        onTap: c.tapLoop,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      _time(c.seconds),
                      textAlign: TextAlign.right,
                      style: PcFonts.style(
                        size: 13,
                        color: Pc.muted,
                      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _Round(label: 'Back 5 seconds', text: '−5', onTap: () => c.nudge(-5)),
                  const SizedBox(width: 18),
                  GlassPlayButton(
                    size: 76,
                    playing: c.playing,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      c.togglePlay();
                    },
                    playLabel: 'Play',
                    stopLabel: 'Pause',
                  ),
                  const SizedBox(width: 18),
                  _Round(label: 'Forward 5 seconds', text: '+5', onTap: () => c.nudge(5)),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
                decoration: BoxDecoration(
                  color: Pc.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Pc.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final s in _order)
                      Expanded(
                        child: _Strip(c: c, stem: s),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text('Play along without', style: PcFonts.style(size: 13, color: Pc.muted)),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final s in _order) ...[
                    if (s != _order.first) const SizedBox(width: 8),
                    Expanded(
                      child: _Pill(
                        label: s.short,
                        dot: _colour(s),
                        semantics: 'Play along without ${s.label}',
                        active:
                            c.mix[s.index].muted &&
                            !c.mix.any((m) => m.solo) &&
                            c.mix.where((m) => m.muted).length == 1,
                        onTap: () => c.playAlongWithout(s),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The song as four lanes, one per part, drawn from the outline the phone
/// kept while splitting. Parts you have turned off fade back. Tap or drag to
/// move through the song.
class _Lanes extends StatefulWidget {
  const _Lanes({required this.c, required this.fraction});

  final SplitterController c;
  final double fraction;

  @override
  State<_Lanes> createState() => _LanesState();
}

class _LanesState extends State<_Lanes> {
  double? _drag;

  void _to(Offset local, double width) {
    setState(() => _drag = (local.dx / width).clamp(0.0, 1.0));
  }

  void _end() {
    final d = _drag;
    setState(() => _drag = null);
    if (d != null) widget.c.seek(d);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final f = (_drag ?? widget.fraction).clamp(0.0, 1.0);
    final gains = c.gains;
    return Semantics(
      slider: true,
      label: 'Position',
      value: '${_time(f * c.seconds)} of ${_time(c.seconds)}',
      increasedValue: _time(math.min(c.seconds, f * c.seconds + 5)),
      decreasedValue: _time(math.max(0, f * c.seconds - 5)),
      onIncrease: () => c.nudge(5),
      onDecrease: () => c.nudge(-5),
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _to(d.localPosition, box.maxWidth),
          onTapUp: (_) => _end(),
          onHorizontalDragStart: (d) => _to(d.localPosition, box.maxWidth),
          onHorizontalDragUpdate: (d) => _to(d.localPosition, box.maxWidth),
          onHorizontalDragEnd: (_) => _end(),
          child: SizedBox(
            height: 132,
            width: double.infinity,
            child: CustomPaint(
              painter: _LanesPainter(
                peaks: c.open?.peaks,
                order: _order,
                heard: [for (final s in _order) gains[s.index]],
                fraction: f,
                loopStart: c.loopStart == null || c.frames == 0 ? null : c.loopStart! / c.frames,
                loopEnd: c.loopEnd == null || c.frames == 0 ? null : c.loopEnd! / c.frames,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LanesPainter extends CustomPainter {
  _LanesPainter({
    required this.peaks,
    required this.order,
    required this.heard,
    required this.fraction,
    this.loopStart,
    this.loopEnd,
    this.mini = false,
  });

  final List<List<double>>? peaks;
  final List<Stem> order;
  final List<double> heard;
  final double fraction;
  final double? loopStart;
  final double? loopEnd;

  /// The small version in the song list: no playhead, thinner bars.
  final bool mini;

  @override
  void paint(Canvas canvas, Size size) {
    final gap = mini ? 2.0 : 6.0;
    final laneH = (size.height - gap * (order.length - 1)) / order.length;
    final px = fraction * size.width;

    if (loopStart != null) {
      final a = loopStart! * size.width;
      final b = (loopEnd ?? loopStart!) * size.width;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(a, -4, math.max(b, a + 2), size.height + 4),
          const Radius.circular(6),
        ),
        Paint()..color = Pc.blueTint,
      );
    }

    for (var lane = 0; lane < order.length; lane++) {
      final stem = order[lane];
      final top = lane * (laneH + gap);
      final mid = top + laneH / 2;
      final on = heard[lane] > 0;
      final colour = _colour(stem);
      final bars = mini ? 32 : 96;
      final barW = size.width / bars;
      final p = peaks?[stem.index];
      final played = Paint()..color = colour.withValues(alpha: on ? 0.95 : 0.22);
      final ahead = Paint()..color = colour.withValues(alpha: on ? 0.42 : 0.12);
      for (var i = 0; i < bars; i++) {
        double level;
        if (p == null || p.isEmpty) {
          level = 0.08;
        } else {
          // The loudest of the slices under this bar, with a gentle curve
          // so quiet parts still show.
          final from = i * p.length ~/ bars;
          final to = math.max(from + 1, (i + 1) * p.length ~/ bars);
          var m = 0.0;
          for (var k = from; k < to && k < p.length; k++) {
            m = math.max(m, p[k]);
          }
          level = math.sqrt(m.clamp(0.0, 1.0));
        }
        final h = math.max(mini ? 1.0 : 1.5, level * laneH * heard[lane].clamp(0.35, 1.0));
        final x = i * barW;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + barW * 0.18, mid - h / 2, barW * 0.64, h),
            Radius.circular(barW * 0.32),
          ),
          !mini && x + barW / 2 <= px ? played : ahead,
        );
      }
    }

    if (!mini) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(px - 1, -6, 2, size.height + 12),
          const Radius.circular(1),
        ),
        Paint()..color = Pc.text,
      );
    }
  }

  @override
  bool shouldRepaint(_LanesPainter old) =>
      old.peaks != peaks ||
      old.fraction != fraction ||
      old.loopStart != loopStart ||
      old.loopEnd != loopEnd ||
      !listEquals(old.heard, heard);
}

/// One channel strip: name, mute and solo, and a fader.
class _Strip extends StatelessWidget {
  const _Strip({required this.c, required this.stem});

  final SplitterController c;
  final Stem stem;

  @override
  Widget build(BuildContext context) {
    final m = c.mix[stem.index];
    final heard = c.gains[stem.index] > 0;
    return Column(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _colour(stem).withValues(alpha: heard ? 1 : 0.3),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 34,
          child: Center(
            child: Text(
              stem.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: PcFonts.style(
                size: 13,
                height: 1.15,
                color: heard ? Pc.text : Pc.muted,
                weight: FontWeight.w500,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 120,
          child: RotatedBox(
            quarterTurns: 3,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 6,
                activeTrackColor: heard ? _colour(stem) : Pc.muted.withValues(alpha: 0.4),
                inactiveTrackColor: Pc.border,
                thumbColor: Pc.text,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
              ),
              child: Slider(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                value: m.volume,
                semanticFormatterCallback: (v) => '${stem.label} ${(v * 100).round()} percent',
                onChanged: (v) => c.setVolume(stem, v),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        _Toggle(
          text: 'M',
          label: m.muted ? 'Unmute ${stem.label}' : 'Mute ${stem.label}',
          on: m.muted,
          color: Pc.text,
          onTap: () => c.toggleMute(stem),
        ),
        const SizedBox(height: 6),
        _Toggle(
          text: 'S',
          label: m.solo ? 'Stop soloing ${stem.label}' : 'Solo ${stem.label}',
          on: m.solo,
          color: Pc.accent,
          onTap: () => c.toggleSolo(stem),
        ),
      ],
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.text,
    required this.label,
    required this.on,
    required this.color,
    required this.onTap,
  });

  final String text;
  final String label;
  final bool on;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: on,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 48,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: on ? color.withValues(alpha: 0.18) : Colors.transparent,
            border: Border.all(color: on ? color : Pc.border),
          ),
          child: Text(
            text,
            style: PcFonts.style(size: 14, color: on ? color : Pc.muted, weight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

/// A small pill under the lanes: marks a loop's start and end, then stops it.
class _LoopChip extends StatelessWidget {
  const _LoopChip({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        // 48 tall to touch, 32 tall to see.
        child: SizedBox(
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: active ? Pc.blueTint : Pc.surface,
                border: Border.all(color: active ? Pc.violetSoft : Pc.border),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(
                      size: const Size(14, 14),
                      painter: _LoopGlyph(active ? Pc.accent : Pc.muted),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: PcFonts.style(
                        size: 13,
                        weight: FontWeight.w500,
                        color: active ? Pc.accent : Pc.text,
                      ),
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

/// Two arrows chasing each other round.
class _LoopGlyph extends CustomPainter {
  const _LoopGlyph(this.colour);

  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final r = Rect.fromLTWH(1.5, 3, size.width - 3, size.height - 6);
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    canvas.drawRRect(rr, p);
    final head = Paint()..color = colour;
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.62, 0.5)
        ..lineTo(size.width * 0.82, 3)
        ..lineTo(size.width * 0.62, 5.5)
        ..close(),
      head,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.38, size.height - 0.5)
        ..lineTo(size.width * 0.18, size.height - 3)
        ..lineTo(size.width * 0.38, size.height - 5.5)
        ..close(),
      head,
    );
  }

  @override
  bool shouldRepaint(_LoopGlyph old) => old.colour != colour;
}

class _Round extends StatelessWidget {
  const _Round({required this.label, required this.text, required this.onTap});

  final String label;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Pc.surface,
        shape: const CircleBorder(side: BorderSide(color: Pc.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Center(child: Text(text, style: PcFonts.style(size: 15))),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.onTap,
    this.active = false,
    this.dot,
    this.semantics,
  });

  final String label;
  final Future<void> Function()? onTap;
  final bool active;
  final Color? dot;
  final String? semantics;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final button = SizedBox(
      height: 48,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: active ? Pc.accent : Pc.text,
          disabledForegroundColor: Pc.muted.withValues(alpha: 0.8),
          side: BorderSide(color: active ? Pc.violetSoft : Pc.border),
          backgroundColor: active ? Pc.blueTint : (enabled ? Pc.surface : Colors.transparent),
          shape: const StadiumBorder(),
          padding: EdgeInsets.symmetric(horizontal: dot == null ? 18 : 6),
          textStyle: PcFonts.style(size: 14, weight: FontWeight.w500),
        ),
        onPressed: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap!();
              }
            : null,
        child: dot == null
            ? Text(label)
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
                    ),
                    const SizedBox(width: 6),
                    Text(label),
                  ],
                ),
              ),
      ),
    );
    if (semantics == null) return button;
    return Semantics(
      label: semantics,
      button: true,
      selected: active,
      excludeSemantics: true,
      child: button,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, this.warn = false, this.onClose});

  final String text;
  final bool warn;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: warn ? const Color(0x1FFF8A7D) : Pc.blueTint,
          border: Border.all(color: warn ? const Color(0x66FF8A7D) : Pc.violetSoft),
        ),
        child: Row(
          children: [
            Expanded(child: Text(text, style: PcFonts.style(size: 14, height: 1.4))),
            if (onClose != null)
              IconButton(
                tooltip: 'Dismiss',
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18, color: Pc.muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// A thin bin, drawn like the app's other line glyphs.
class _BinPainter extends CustomPainter {
  const _BinPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Paint()
      ..color = Pc.muted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(Offset(w * 0.14, h * 0.24), Offset(w * 0.86, h * 0.24), p);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.38, h * 0.24)
        ..lineTo(w * 0.38, h * 0.1)
        ..lineTo(w * 0.62, h * 0.1)
        ..lineTo(w * 0.62, h * 0.24),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.24, h * 0.24)
        ..lineTo(w * 0.3, h * 0.9)
        ..lineTo(w * 0.7, h * 0.9)
        ..lineTo(w * 0.76, h * 0.24),
      p,
    );
    canvas.drawLine(Offset(w * 0.44, h * 0.4), Offset(w * 0.45, h * 0.74), p);
    canvas.drawLine(Offset(w * 0.56, h * 0.4), Offset(w * 0.55, h * 0.74), p);
  }

  @override
  bool shouldRepaint(_BinPainter old) => false;
}
