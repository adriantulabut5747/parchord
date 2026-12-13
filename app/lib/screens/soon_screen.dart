import 'package:material_ui/material_ui.dart';

import '../menu/tools.dart';
import '../theme/parchord_theme.dart';
import '../tuner/tuner_controller.dart';
import '../widgets/hum.dart';

/// A tab for a tool that isn't built yet: the Simulator and the Player.
class SoonScreen extends StatelessWidget {
  const SoonScreen({super.key, required this.tool});

  final ToolId tool;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight - 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Hum(mood: HumMood.listening, size: 84),
              const SizedBox(height: 28),
              const Row(mainAxisSize: MainAxisSize.min, children: [PcTag('Soon')]),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                child: Text(tool.title, style: PcFonts.display(52), textAlign: TextAlign.center),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  '${tool.description} Hum is still working on this one.',
                  textAlign: TextAlign.center,
                  style: PcFonts.style(size: 16, color: Pc.muted, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
