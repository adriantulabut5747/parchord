import 'package:material_ui/material_ui.dart';

import '../menu/menu_prefs.dart';
import '../menu/tools.dart';
import '../practice/practice_log.dart';
import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart';
import '../widgets/chrome.dart';
import '../widgets/hum.dart';
import '../widgets/scene.dart';

/// The Menu, where the app opens: Hum says hello, today's practice, your
/// recent tools and favourites, then every tool.
class MenuScreen extends StatelessWidget {
  const MenuScreen({
    super.key,
    required this.prefs,
    required this.practice,
    required this.onOpen,
    this.splitterAppOnly = false,
    this.now,
  });

  final MenuPrefs prefs;
  final PracticeLog practice;
  final ValueChanged<ToolId> onOpen;

  /// On the web preview the splitter opens a note that it's in the app only.
  final bool splitterAppOnly;

  /// For tests; defaults to the current time.
  final DateTime? now;

  static String greeting(DateTime time) {
    final h = time.hour;
    if (h >= 5 && h < 12) return 'Good morning';
    if (h >= 12 && h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String? _tag(ToolId t) => t == ToolId.splitter && splitterAppOnly ? 'App only' : null;

  @override
  Widget build(BuildContext context) {
    final headline = PcFonts.display(44)
        .copyWith(shadows: const [Shadow(color: Color(0x99000000), blurRadius: 18)]);

    return ListenableBuilder(
      listenable: Listenable.merge([prefs, practice]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final heroHeight = (constraints.maxHeight * 0.4).clamp(230.0, 320.0);
          final columns = (constraints.maxWidth / 240).floor().clamp(2, 4);
          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The hero: headline over the night scene, Hum on the hill.
                SizedBox(
                  height: heroHeight,
                  child: Stack(
                    children: [
                      const Positioned.fill(child: NightScene()),
                      Positioned(
                        left: 20,
                        right: 20,
                        top: 8,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${greeting(now ?? DateTime.now())}. Hum is warmed up.',
                              style: PcFonts.style(size: 15, color: Pc.muted, height: 1.35),
                            ),
                            const SizedBox(height: 10),
                            Semantics(
                              header: true,
                              child: Text('Tune up,\nthen play.', style: headline),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: heroHeight * 0.075,
                        child: const Center(child: Hum(mood: HumMood.listening, size: 54)),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _PracticeCard(log: practice, onTap: () => onOpen(ToolId.practice)),
                      if (prefs.recent.isNotEmpty) ...[
                        const _Label('Recent'),
                        _QuickRow(kind: 'Recent', tools: prefs.recent, onOpen: onOpen, tagOf: _tag),
                      ],
                      const _Label('Favourites'),
                      if (prefs.favourites.isEmpty)
                        Text(
                          'Tap the star on any tool below to keep it here.',
                          style: PcFonts.style(size: 14, color: Pc.muted),
                        )
                      else
                        _QuickRow(
                          kind: 'Favourite',
                          tools: prefs.favourites,
                          onOpen: onOpen,
                          tagOf: _tag,
                        ),
                      const _Label('Every tool'),
                      for (var i = 0; i < ToolId.values.length; i += columns)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var j = i; j < i + columns; j++) ...[
                                if (j > i) const SizedBox(width: 10),
                                Expanded(
                                  child: j < ToolId.values.length
                                      ? _ToolTile(
                                          tool: ToolId.values[j],
                                          tag: _tag(ToolId.values[j]),
                                          favourite: prefs.isFavourite(ToolId.values[j]),
                                          onOpen: () => onOpen(ToolId.values[j]),
                                          onStar: () => prefs.toggleFavourite(ToolId.values[j]),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),
                      ArrowPillButton(label: 'Tune up', onPressed: () => onOpen(ToolId.tuner)),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(text, style: PcFonts.style(size: 13, color: Pc.muted, letterSpacingEm: 0.02)),
    ),
  );
}

/// Today's practice at a glance; opens the practice screen.
class _PracticeCard extends StatelessWidget {
  const _PracticeCard({required this.log, required this.onTap});

  final PracticeLog log;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final streak = log.streak;
    final today = log.todaySeconds ~/ 60;
    final streakText = streak == 1 ? '1 day' : '$streak days';
    return Semantics(
      button: true,
      label: 'Practice today: $today of ${log.goalMinutes} minutes. Streak $streakText',
      excludeSemantics: true,
      child: Material(
        color: Pc.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: log.running ? Pc.violetSoft : Pc.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            log.running ? 'Practising now' : 'Practice today',
                            style: PcFonts.style(
                              size: 13,
                              color: log.running ? Pc.accent : Pc.muted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text('$today', style: PcFonts.display(32)),
                              const SizedBox(width: 6),
                              Text(
                                'of ${log.goalMinutes} min',
                                style: PcFonts.style(size: 15, color: Pc.muted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Streak', style: PcFonts.style(size: 13, color: Pc.muted)),
                        const SizedBox(height: 6),
                        Text(
                          streakText,
                          style: PcFonts.style(
                            size: 20,
                            weight: FontWeight.w500,
                            letterSpacingEm: -0.03,
                            color: streak > 0 ? Pc.accent : Pc.text,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 4,
                    child: Stack(
                      children: [
                        const Positioned.fill(child: ColoredBox(color: Pc.border)),
                        FractionallySizedBox(
                          widthFactor: log.todayProgress.clamp(0.0, 1.0),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [Pc.blue, Pc.accent]),
                            ),
                            child: SizedBox.expand(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of small cards, for the recent tools and the favourites.
class _QuickRow extends StatelessWidget {
  const _QuickRow({
    required this.kind,
    required this.tools,
    required this.onOpen,
    required this.tagOf,
  });

  final String kind;
  final List<ToolId> tools;
  final ValueChanged<ToolId> onOpen;
  final String? Function(ToolId) tagOf;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final t in tools) ...[
            if (t != tools.first) const SizedBox(width: 10),
            Semantics(
              button: true,
              label: '$kind: ${t.title}${t.soon ? ', coming soon' : ''}',
              excludeSemantics: true,
              child: Opacity(
                opacity: t.soon ? 0.45 : 1,
                child: Material(
                  color: Pc.surface.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onOpen(t),
                    child: Container(
                      width: 132,
                      height: 84,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Pc.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(t.number, style: PcFonts.style(size: 12, color: Pc.muted)),
                              const Spacer(),
                              if (t.soon || tagOf(t) != null)
                                Text(
                                  tagOf(t) ?? 'Soon',
                                  style: PcFonts.style(size: 11, color: Pc.muted),
                                ),
                            ],
                          ),
                          const Spacer(),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(t.title, style: PcFonts.display(24)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One tool in the grid, with a star to keep it in the favourites.
class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.tool,
    required this.favourite,
    required this.onOpen,
    required this.onStar,
    this.tag,
  });

  final ToolId tool;
  final bool favourite;
  final VoidCallback onOpen;
  final VoidCallback onStar;

  /// Replaces Ready or Soon.
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final live = !tool.soon;
    // Every tool is ready but two, so only the exceptions get a tag.
    final status = tag ?? (live ? null : 'Soon');
    final tile = Material(
      color: Pc.surface.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          height: 158,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Pc.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 28,
                child: Row(
                  children: [
                    Text(tool.number, style: PcFonts.style(size: 13, color: Pc.muted)),
                    if (status != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: PcTag(status),
                        ),
                      ),
                    ],
                    // Room for the star.
                    const SizedBox(width: 30),
                  ],
                ),
              ),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(tool.title, style: PcFonts.display(26)),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 13 * 1.3 * 3,
                child: Text(
                  tool.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: PcFonts.style(size: 13, color: Pc.muted, height: 1.3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Stack(
      children: [
        Semantics(
          button: true,
          label: '${tool.title}. ${tool.description} ${tag ?? (live ? 'Ready' : 'Coming soon')}',
          excludeSemantics: true,
          child: Opacity(opacity: live ? 1 : 0.45, child: tile),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: Tooltip(
            message: favourite
                ? 'Remove ${tool.title} from favourites'
                : 'Add ${tool.title} to favourites',
            child: Semantics(
              button: true,
              toggled: favourite,
              label: favourite
                  ? 'Remove ${tool.title} from favourites'
                  : 'Add ${tool.title} to favourites',
              excludeSemantics: true,
              child: InkResponse(
                onTap: onStar,
                radius: 22,
                child: SizedBox.square(
                  dimension: 44,
                  child: Center(
                    child: CustomPaint(
                      size: const Size(18, 18),
                      painter: _StarPainter(filled: favourite),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StarPainter extends CustomPainter {
  const _StarPainter({required this.filled});

  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path()
      ..moveTo(12, 2.8)
      ..lineTo(14.7, 8.6)
      ..lineTo(21, 9.3)
      ..lineTo(16.3, 13.6)
      ..lineTo(17.6, 19.9)
      ..lineTo(12, 16.7)
      ..lineTo(6.4, 19.9)
      ..lineTo(7.7, 13.6)
      ..lineTo(3, 9.3)
      ..lineTo(9.3, 8.6)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = filled ? Pc.accent : Pc.muted
        ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.filled != filled;
}
