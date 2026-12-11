import 'package:material_ui/material_ui.dart';

import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart';
import '../widgets/chrome.dart';
import '../widgets/hum.dart';

/// Home: Hum says hello, and the tools are big numbered rows.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onTuneUp, this.now});

  final VoidCallback onTuneUp;

  /// For tests; defaults to the current time.
  final DateTime? now;

  static String greeting(DateTime time) {
    final h = time.hour;
    if (h >= 5 && h < 12) return 'Good morning';
    if (h >= 12 && h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final tools = [
      _Tool('01', 'Tuner', 'Tune any string by ear or by tap.', live: true, onTap: onTuneUp),
      const _Tool('02', 'Splitter', 'Drums, bass, guitar and vocals apart.'),
      const _Tool('03', 'Chords', 'Every chord, with finger shapes.'),
      const _Tool('04', 'Player', 'Your songs with lyrics and chords.'),
    ];
    final headline = PcFonts.display(46);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Hum(mood: HumMood.listening, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting(now ?? DateTime.now()).toUpperCase(),
                      style: PcFonts.style(
                        size: 11,
                        letterSpacingEm: 0.14,
                        color: Pc.muted,
                        height: 1.35,
                      ),
                    ),
                    Text("Hum's ready when you are.", style: PcFonts.style(size: 15, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Semantics(
            header: true,
            label: 'Your music, all in one place.',
            excludeSemantics: true,
            child: Text.rich(
              TextSpan(
                text: 'Your music, all in one ',
                style: headline,
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: GradientText('place.', style: headline, gradient: Pc.headlineGradient),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          for (final tool in tools) _ToolRow(tool: tool),
          const SizedBox(height: 24),
          ArrowPillButton(label: 'Tune up', onPressed: onTuneUp),
        ],
      ),
    );
  }
}

class _Tool {
  const _Tool(this.num, this.title, this.desc, {this.live = false, this.onTap});

  final String num;
  final String title;
  final String desc;
  final bool live;
  final VoidCallback? onTap;
}

class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.tool});

  final _Tool tool;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Pc.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(tool.num, style: PcFonts.style(size: 13, color: Pc.muted)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tool.title, style: PcFonts.display(34)),
                const SizedBox(height: 4),
                Text(tool.desc, style: PcFonts.style(size: 14, color: Pc.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PcTag(tool.live ? 'Ready' : 'Soon', live: tool.live),
        ],
      ),
    );

    return Semantics(
      button: tool.onTap != null,
      label: '${tool.title}. ${tool.desc} ${tool.live ? 'Ready' : 'Coming soon'}',
      excludeSemantics: true,
      child: Opacity(
        opacity: tool.live ? 1 : 0.5,
        child: tool.onTap == null ? row : InkWell(onTap: tool.onTap, child: row),
      ),
    );
  }
}
