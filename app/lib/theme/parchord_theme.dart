import 'package:material_ui/material_ui.dart';

/// Colours from the plan's UI and look section.
abstract final class Pc {
  static const background = Color(0xFF1C1D20);
  static const surface = Color(0xFF15161C);
  static const text = Color(0xFFF3F3F1);
  static const muted = Color(0xFF8B8E94);
  static const border = Color(0x1FF3F3F1); // rgba(243,243,241,0.12)
  static const accent = Color(0xFFC3CAFF);
  static const onAccent = Color(0xFF0A0A0A);
  static const blue = Color(0xFF3446F0);
  static const violet = Color(0xFF9B8CFF);
  static const violetSoft = Color(0x859B8CFF); // rgba(155,140,255,0.52)
  static const blueTint = Color(0x293446F0); // rgba(52,70,240,0.16)
  static const navGlass = Color(0xD915161C); // rgba(21,22,28,0.85)

  static const heroShadow = [
    BoxShadow(color: Color(0x73000000), offset: Offset(0, 30), blurRadius: 80),
  ];

  /// The headline's last word: white into lavender into violet.
  static const headlineGradient = LinearGradient(
    colors: [text, accent, violet],
    stops: [0, 0.45, 1],
  );

  /// The octave next to the big note.
  static const octaveGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, violet],
  );
}

/// Inter Tight everywhere, bundled with the app (assets/fonts) so it
/// works offline and never pops in late. Widget tests turn it off and use the
/// test font.
abstract final class PcFonts {
  static const family = 'InterTight';
  static bool useBundledFont = true;

  static TextStyle style({
    double size = 16,
    FontWeight weight = FontWeight.w400,
    double? letterSpacingEm,
    double? height,
    Color color = Pc.text,
  }) {
    return TextStyle(
      fontFamily: useBundledFont ? family : null,
      // Inter Tight has no ♯ or ♭, so those come from Noto Music.
      fontFamilyFallback: useBundledFont ? const ['Accidentals'] : null,
      fontSize: size,
      fontWeight: weight,
      letterSpacing: letterSpacingEm == null ? null : letterSpacingEm * size,
      height: height,
      color: color,
    );
  }

  /// Big headings: weight 400, -0.05em, line height 0.98.
  static TextStyle display(double size, {Color color = Pc.text}) =>
      style(size: size, letterSpacingEm: -0.05, height: 0.98, color: color);
}

ThemeData parchordTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: Pc.background,
    colorScheme: const ColorScheme.dark(
      primary: Pc.accent,
      onPrimary: Pc.onAccent,
      secondary: Pc.blue,
      surface: Pc.surface,
      onSurface: Pc.text,
      outline: Pc.border,
    ),
    splashFactory: InkRipple.splashFactory,
  );
  final textTheme = PcFonts.useBundledFont
      ? base.textTheme.apply(fontFamily: PcFonts.family)
      : base.textTheme;
  return base.copyWith(
    textTheme: textTheme.apply(bodyColor: Pc.text, displayColor: Pc.text),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Pc.surface,
      showDragHandle: true,
      dragHandleColor: Pc.muted,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: Pc.accent,
      inactiveTrackColor: Pc.border,
      thumbColor: Pc.text,
      overlayColor: Color(0x22C3CAFF),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Pc.onAccent : Pc.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Pc.accent : Pc.surface,
      ),
    ),
  );
}

/// A pill-shaped tag, like "Ready" or "Soon".
class PcTag extends StatelessWidget {
  const PcTag(this.label, {super.key, this.live = false});

  final String label;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: live ? Pc.blueTint : null,
        border: Border.all(color: live ? Pc.violetSoft : Pc.border),
      ),
      child: Text(label, style: PcFonts.style(size: 13, color: live ? Pc.accent : Pc.muted)),
    );
  }
}

/// Text painted with a gradient, for the lavender last word of a headline.
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.style, required this.gradient});

  final String text;
  final TextStyle style;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: gradient.createShader,
      child: Text(text, style: style),
    );
  }
}

/// The soft blue glow behind a screen's hero: a circle of blue that fades
/// out, centred on the top or bottom edge of a box that bleeds past the
/// screen.
class BlueGlow extends StatelessWidget {
  const BlueGlow({super.key, required this.fromBottom, this.strength = 0.42});

  final bool fromBottom;
  final double strength;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: fromBottom ? Alignment.bottomCenter : Alignment.topCenter,
            radius: 1,
            colors: [
              Pc.blue.withValues(alpha: strength),
              Pc.blue.withValues(alpha: 0),
            ],
            stops: const [0, 0.64],
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}
