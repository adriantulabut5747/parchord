import 'dart:async';

import 'package:flutter/foundation.dart';

import '../audio/speaker.dart';
import '../audio/synth.dart';

/// How loud one beat of the bar is.
enum BeatLevel {
  accent('accent'),
  normal('normal'),
  silent('silent');

  const BeatLevel(this.label);
  final String label;

  /// Tapping a beat goes accent, normal, silent, then back to accent.
  BeatLevel get next => BeatLevel.values[(index + 1) % BeatLevel.values.length];

  int get synthLevel => switch (this) {
    BeatLevel.accent => 2,
    BeatLevel.normal => 1,
    BeatLevel.silent => 0,
  };
}

/// One way to split a beat.
class Subdivision {
  const Subdivision(this.count, this.name);
  final int count;
  final String name;

  static const all = [
    Subdivision(1, 'Quarters'),
    Subdivision(2, 'Eighths'),
    Subdivision(3, 'Triplets'),
    Subdivision(4, 'Sixteenths'),
  ];
}

/// Where the metronome is in the bar: the beat and how far through it.
class BeatPosition {
  const BeatPosition(this.beat, this.phase, this.beatsSinceStart);
  final int beat;

  /// 0 at the click, rising to 1 just before the next one.
  final double phase;
  final int beatsSinceStart;
}

/// The metronome: tempo, the bar, tap tempo and the loop on the speaker.
///
/// The whole bar is made in code as one sound and looped by the speaker,
/// so the clicks keep perfect time even when the screen is busy. The screen
/// reads [position] each frame to swing the arm in step.
class Metronome extends ChangeNotifier {
  Metronome({
    required this.speaker,
    Synth? synth,
    Duration Function()? clock,
    this.debounce = const Duration(milliseconds: 90),
  }) : _synth = synth ?? Synth(sampleRate: speaker.sampleRate),
       _clock = clock ?? _stopwatchClock();

  static const minBpm = 30;
  static const maxBpm = 260;

  final Speaker speaker;
  final Synth _synth;
  final Duration Function() _clock;

  /// How long a change waits before the loop is remade, so dragging the
  /// tempo doesn't remake it on every frame.
  final Duration debounce;

  int _bpm = 96;
  int _beats = 4;
  int _subdivision = 1;
  List<BeatLevel> _levels = _defaultLevels(4);
  bool _playing = false;
  Duration _startedAt = Duration.zero;
  Timer? _pending;
  final List<Duration> _taps = [];

  int get bpm => _bpm;
  int get beats => _beats;
  int get subdivision => _subdivision;
  List<BeatLevel> get levels => List.unmodifiable(_levels);
  bool get playing => _playing;

  /// Seconds per beat.
  double get beatSeconds => 60 / _bpm;

  static Duration Function() _stopwatchClock() {
    final sw = Stopwatch()..start();
    return () => sw.elapsed;
  }

  static List<BeatLevel> _defaultLevels(int beats) => [
    for (var i = 0; i < beats; i++) i == 0 ? BeatLevel.accent : BeatLevel.normal,
  ];

  /// The traditional Italian name for a tempo, and what it means.
  static (String, String) tempoName(int bpm) {
    if (bpm < 46) return ('Grave', 'slow and solemn');
    if (bpm < 60) return ('Largo', 'broad');
    if (bpm < 72) return ('Adagio', 'slow, at ease');
    if (bpm < 88) return ('Andante', 'at a walking pace');
    if (bpm < 108) return ('Moderato', 'steady and relaxed');
    if (bpm < 132) return ('Allegro', 'quick and bright');
    if (bpm < 168) return ('Vivace', 'lively');
    if (bpm < 200) return ('Presto', 'very fast');
    return ('Prestissimo', 'as fast as you can');
  }

  void setBpm(num value) {
    final v = value.round().clamp(minBpm, maxBpm);
    if (v == _bpm) return;
    _bpm = v;
    _changed();
  }

  void nudge(int by) => setBpm(_bpm + by);

  void setBeats(int value) {
    final v = value.clamp(1, 12);
    if (v == _beats) return;
    _levels = [
      for (var i = 0; i < v; i++)
        i < _levels.length ? _levels[i] : (i == 0 ? BeatLevel.accent : BeatLevel.normal),
    ];
    _beats = v;
    _changed();
  }

  void setSubdivision(int value) {
    if (value == _subdivision || !Subdivision.all.any((s) => s.count == value)) return;
    _subdivision = value;
    _changed();
  }

  void cycleLevel(int beat) {
    if (beat < 0 || beat >= _beats) return;
    _levels = [..._levels]..[beat] = _levels[beat].next;
    _changed();
  }

  /// Tap along with the music: the tempo follows the last few taps.
  /// A pause of two seconds starts a new count.
  void tap() {
    final now = _clock();
    if (_taps.isNotEmpty && now - _taps.last > const Duration(seconds: 2)) _taps.clear();
    _taps.add(now);
    if (_taps.length > 5) _taps.removeAt(0);
    if (_taps.length < 2) {
      notifyListeners();
      return;
    }
    final span = (_taps.last - _taps.first).inMicroseconds / (_taps.length - 1);
    setBpm(60e6 / span);
  }

  /// How many taps are in the current count, for the screen.
  int get tapCount => _taps.length;

  void toggle() => _playing ? stop() : start();

  void start() {
    if (_playing) return;
    _playing = true;
    _restart();
    notifyListeners();
  }

  void stop() {
    if (!_playing) return;
    _playing = false;
    _pending?.cancel();
    speaker.stopLoop();
    notifyListeners();
  }

  /// Where the metronome is now, or null when stopped.
  BeatPosition? get position {
    if (!_playing) return null;
    final t = (_clock() - _startedAt).inMicroseconds / 1e6;
    final beatsIn = t / beatSeconds;
    final whole = beatsIn.floor();
    return BeatPosition(whole % _beats, beatsIn - whole, whole);
  }

  void _changed() {
    notifyListeners();
    if (!_playing) return;
    _pending?.cancel();
    if (debounce == Duration.zero) {
      _restart();
    } else {
      _pending = Timer(debounce, _restart);
    }
  }

  void _restart() {
    if (!_playing) return;
    final bar = _synth.bar(
      bpm: _bpm.toDouble(),
      beats: _beats,
      subdivision: _subdivision,
      levels: [for (final l in _levels) l.synthLevel],
    );
    _startedAt = _clock();
    final token = ++_loops;
    // The loop starts once the platform has the samples; line the arm up
    // with that moment.
    speaker.loop(bar).then((_) {
      if (token == _loops && _playing) _startedAt = _clock();
    }, onError: (_) {});
  }

  int _loops = 0;

  @override
  void dispose() {
    _pending?.cancel();
    if (_playing) speaker.stopLoop();
    super.dispose();
  }
}
