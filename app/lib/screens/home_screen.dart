import 'package:material_ui/material_ui.dart';

import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart';
import '../widgets/chrome.dart';
import '../widgets/hum.dart';
import '../widgets/scene.dart';

/// Home: Hum says hello, and the tools are big numbered rows.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onTuneUp,
    required this.onChords,
    required this.onMetronome,
    this.onScales,
    this.onProgressions,
    this.onPractice,
    this.onRecorder,
    this.onLooper,
    this.onSplitter,
    this.splitterAppOnly = false,
    this.now,
  });

  final VoidCallback onTuneUp;
  final VoidCallback onChords;
  final VoidCallback onMetronome;
  final VoidCallback? onScales;
  final VoidCallback? onProgressions;
  final VoidCallback? onPractice;
  final VoidCallback? onRecorder;
  final VoidCallback? onLooper;
  final VoidCallback? onSplitter;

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

  @override
  Widget build(BuildContext context) {
    final tools = [
      _Tool('01', 'Tuner', 'Tune any string by ear or by tap.', live: true, onTap: onTuneUp),
      _Tool('02', 'Chords', '204 chords, every shape up the neck.', live: true, onTap: onChords),
      _Tool(
        '03',
        'Metronome',
        'Tap the tempo, set the accents, keep time.',
        live: true,
        onTap: onMetronome,
      ),
      _Tool(
        '04',
        'Scales',
        'Every key on the neck, played up and back down.',
        live: onScales != null,
        onTap: onScales,
      ),
      _Tool(
        '05',
        'Progressions',
        'The changes behind thousands of songs, in any key.',
        live: onProgressions != null,
        onTap: onProgressions,
      ),
      _Tool(
        '06',
        'Practice',
        'A daily goal, streaks, and Hum keeping count.',
        live: onPractice != null,
        onTap: onPractice,
      ),
      _Tool(
        '07',
        'Recorder',
        'Catch an idea before it slips away.',
        live: onRecorder != null,
        onTap: onRecorder,
      ),
      _Tool(
        '08',
        'Looper',
        'Stomp, play, stack layers. A band of one.',
        live: onLooper != null,
        onTap: onLooper,
      ),
      _Tool(
        '09',
        'Splitter',
        'Drums, bass, guitar and vocals apart.',
        live: onSplitter != null,
        onTap: onSplitter,
        tag: splitterAppOnly ? 'App only' : null,
      ),
      const _Tool('10', 'Player', 'Your songs with lyrics and chords.'),
    ];
    final headline = PcFonts.display(46)
        .copyWith(shadows: const [Shadow(color: Color(0x99000000), blurRadius: 18)]);

    return LayoutBuilder(
      builder: (context, constraints) {
        final heroHeight = (constraints.maxHeight * 0.52).clamp(290.0, 400.0);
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
                      top: 12,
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
                      child: const Center(child: Hum(mood: HumMood.listening, size: 60)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Tonight\u2019s setlist',
                        style: PcFonts.style(size: 13, color: Pc.muted),
                      ),
                    ),
                    for (final tool in tools) _ToolRow(tool: tool),
                    const SizedBox(height: 24),
                    ArrowPillButton(label: 'Tune up', onPressed: onTuneUp),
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

class _Tool {
  const _Tool(this.num, this.title, this.desc, {this.live = false, this.onTap, this.tag});

  final String num;
  final String title;
  final String desc;
  final bool live;
  final VoidCallback? onTap;

  /// Replaces Ready or Soon.
  final String? tag;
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
                Text(tool.title, style: PcFonts.display(30)),
                const SizedBox(height: 4),
                Text(tool.desc, style: PcFonts.style(size: 14, color: Pc.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PcTag(tool.tag ?? (tool.live ? 'Ready' : 'Soon'), live: tool.live && tool.tag == null),
        ],
      ),
    );

    return Semantics(
      button: tool.onTap != null,
      label: '${tool.title}. ${tool.desc} ${tool.tag ?? (tool.live ? 'Ready' : 'Coming soon')}',
      excludeSemantics: true,
      child: Opacity(
        opacity: tool.live ? 1 : 0.45,
        child: tool.onTap == null ? row : InkWell(onTap: tool.onTap, child: row),
      ),
    );
  }
}
