import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// A slow clock for decoration: Hum floating, stars twinkling, the moon
/// turning, notes drifting up from the amp.
///
/// It ticks 30 times a second instead of on every screen refresh. That motion
/// moves less than a pixel between ticks, so it looks the same, but every
/// tick makes the web build redraw the whole screen, so halving the ticks
/// halves the work on screens where nothing else moves.
///
/// Like a ticker, it stops while its screen is hidden (another tab or a
/// page pushed on top) and when the system asks for reduced motion.
class AmbientClock {
  AmbientClock();

  static const interval = Duration(microseconds: 33333);

  final seconds = ValueNotifier<double>(0);
  final _watch = Stopwatch();
  Timer? _timer;
  double _base = 0;

  bool get isRunning => _timer != null;

  /// Starts or stops the clock. Pass the result of [shouldRun].
  void run(bool on) {
    if (on && _timer == null) {
      // Carry on from wherever the clock was left, or was set to.
      _base = seconds.value;
      _watch
        ..reset()
        ..start();
      _timer = Timer.periodic(interval, (_) {
        seconds.value = _base + _watch.elapsedMicroseconds / 1e6;
      });
    } else if (!on && _timer != null) {
      _timer!.cancel();
      _timer = null;
      _watch.stop();
    }
  }

  /// Whether a widget at [context] should keep the clock going.
  static bool shouldRun(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return !still && TickerMode.valuesOf(context).enabled;
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
    seconds.dispose();
  }
}
