import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../audio/mic.dart';
import '../pitch/notes.dart';
import '../pitch/yin.dart';

/// Hum's four moods, as the plan names them.
enum HumMood { listening, flat, sharp, inTune }

/// What the tuner is hearing right now.
class TunerReading {
  const TunerReading({
    required this.frequency,
    required this.note,
    required this.cents,
    this.stringIndex,
  });

  final double frequency;

  /// The note being tuned to: the string's note, or the nearest note in
  /// chromatic mode.
  final Note note;

  /// Distance from [note], negative when flat.
  final double cents;

  /// The string being tuned, or null in chromatic mode.
  final int? stringIndex;
}

/// Turns microphone samples into a steady reading for the tuner screen.
class TunerController extends ChangeNotifier {
  TunerController({
    required SampleSource source,
    this.bufferSize = 2048,
    this.hopSize = 1024,
    this.inTuneCents = 3,
    this.minClarity = 0.9,
    this.holdTime = const Duration(milliseconds: 1200),
    this.haptics = true,
    DateTime Function()? clock,
  }) : _source = source,
       _clock = clock ?? DateTime.now,
       _window = Float32List(bufferSize),
       _yin = Yin(sampleRate: source.sampleRate, bufferSize: bufferSize);

  final SampleSource _source;
  final DateTime Function() _clock;
  final int bufferSize;
  final int hopSize;

  /// Readings this close to the target count as in tune.
  final double inTuneCents;

  /// Analyses less periodic than this are ignored. Clean strings read 0.98
  /// or more; in a noisy room, readings under 0.9 were often 20 or more
  /// cents out, so showing nothing for a moment is better.
  final double minClarity;

  /// How long the last note stays on screen after the string goes quiet.
  final Duration holdTime;

  /// Whether to buzz the phone once when a string comes into tune.
  final bool haptics;

  final Float32List _window;
  final Yin _yin;
  int _filled = 0;
  int _sinceAnalysis = 0;

  final List<double> _recent = [];
  double? _smoothedCents;
  DateTime? _lastHeard;
  StreamSubscription<Float32List>? _sub;

  MicPermission? _permission;
  MicPermission? get permission => _permission;

  bool _listening = false;
  bool get isListening => _listening;

  String? _error;
  String? get error => _error;

  Tuning _tuning = Tunings.standard;
  Tuning get tuning => _tuning;

  bool _chromatic = false;
  bool get chromatic => _chromatic;

  double _a4 = 440;
  double get a4 => _a4;

  int? _pinnedString;

  /// The string picked by tapping it, or null when the tuner picks for you.
  int? get pinnedString => _pinnedString;

  int _autoString = 0;

  /// The string currently highlighted.
  int get activeString => _pinnedString ?? _autoString;

  TunerReading? _reading;

  /// The latest reading, kept for [holdTime] after the sound stops.
  TunerReading? get reading => _reading;

  /// True while a string is sounding, false while showing a held reading.
  bool _hearing = false;
  bool get isHearing => _hearing;

  HumMood get mood {
    final r = _reading;
    if (r == null || !_hearing) return HumMood.listening;
    if (r.cents.abs() <= inTuneCents) return HumMood.inTune;
    return r.cents < 0 ? HumMood.flat : HumMood.sharp;
  }

  bool _disposed = false;

  /// True between [start] and [stop], so a slow permission check can't turn
  /// the microphone on after the tuner was closed.
  bool _wanted = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Checks the permission and starts listening if it's already granted.
  Future<void> start() async {
    _wanted = true;
    final permission = await _source.permission();
    if (_disposed || !_wanted) return;
    _permission = permission;
    _notify();
    if (_permission == MicPermission.granted) _listen();
  }

  /// Asks for the microphone (or opens settings when Android won't ask again)
  /// and starts listening once it's granted.
  Future<void> allowMicrophone() async {
    if (_permission == MicPermission.blocked) {
      await _source.openSettings();
      return;
    }
    final permission = await _source.requestPermission();
    if (_disposed) return;
    _permission = permission;
    _notify();
    if (_permission == MicPermission.granted && _wanted) _listen();
  }

  void _listen() {
    if (_listening) return;
    _error = null;
    _listening = true;
    _sub = _source.samples().listen(
      addSamples,
      onError: (Object e) {
        _error = e is PlatformException ? (e.message ?? e.code) : '$e';
        _listening = false;
        _sub = null;
        _notify();
      },
      onDone: () {
        _listening = false;
        _sub = null;
      },
    );
    _notify();
  }

  /// Stops the microphone. [start] picks it up again.
  Future<void> stop() async {
    _wanted = false;
    final sub = _sub;
    _sub = null;
    _listening = false;
    _hearing = false;
    _filled = 0;
    _sinceAnalysis = 0;
    _recent.clear();
    _smoothedCents = null;
    await sub?.cancel();
    _notify();
  }

  void setTuning(Tuning tuning) {
    _tuning = tuning;
    _chromatic = false;
    _pinnedString = null;
    _autoString = 0;
    _resetReading();
  }

  void setChromatic(bool value) {
    _chromatic = value;
    _pinnedString = null;
    _resetReading();
  }

  void setA4(double hz) {
    _a4 = hz;
    _resetReading();
  }

  /// Tapping a string tunes to it; tapping it again goes back to automatic.
  void pickString(int index) {
    _pinnedString = _pinnedString == index ? null : index;
    _chromatic = false;
    _resetReading();
  }

  void _resetReading() {
    _reading = null;
    _hearing = false;
    _recent.clear();
    _smoothedCents = null;
    _notify();
  }

  /// Feeds raw samples in. Public so tests can drive the tuner directly.
  @visibleForTesting
  void addSamples(Float32List chunk) {
    var data = chunk;
    if (data.length >= bufferSize) {
      data = Float32List.sublistView(data, data.length - bufferSize);
      _window.setAll(0, data);
      _filled = bufferSize;
    } else {
      final keep = bufferSize - data.length;
      _window.setRange(0, keep, _window, data.length);
      _window.setRange(keep, bufferSize, data);
      _filled = (_filled + data.length).clamp(0, bufferSize);
    }
    _sinceAnalysis += chunk.length;
    if (_filled < bufferSize || _sinceAnalysis < hopSize) return;
    _sinceAnalysis = 0;
    _analyze();
  }

  void _analyze() {
    final now = _clock();
    final estimate = _yin.detect(_window);
    if (estimate == null || estimate.clarity < minClarity) {
      _recent.clear();
      if (_hearing && (_lastHeard == null || now.difference(_lastHeard!) > holdTime)) {
        _hearing = false;
        _smoothedCents = null;
        _notify();
      }
      return;
    }

    // A short median filter throws out the odd octave jump.
    _recent.add(estimate.frequency);
    if (_recent.length > 5) _recent.removeAt(0);
    final sorted = [..._recent]..sort();
    final frequency = sorted[sorted.length ~/ 2];

    final Note target;
    int? stringIndex;
    if (_chromatic) {
      target = nearestNote(frequency, a4: _a4);
    } else {
      stringIndex = _pinnedString ?? _tuning.closestString(frequency, a4: _a4);
      _autoString = _pinnedString == null ? stringIndex : _autoString;
      target = _tuning.strings[stringIndex];
    }

    final cents = centsBetween(frequency, target.frequency(a4: _a4));
    final previous = _reading;
    final sameTarget =
        previous != null && previous.note == target && previous.stringIndex == stringIndex;
    final smoothed = (sameTarget && _smoothedCents != null)
        ? _smoothedCents! + 0.35 * (cents - _smoothedCents!)
        : cents;
    _smoothedCents = smoothed;

    final wasInTune = mood == HumMood.inTune;
    _reading = TunerReading(
      frequency: frequency,
      note: target,
      cents: smoothed,
      stringIndex: stringIndex,
    );
    _hearing = true;
    _lastHeard = now;
    if (haptics && !wasInTune && mood == HumMood.inTune) {
      HapticFeedback.lightImpact();
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _wanted = false;
    _sub?.cancel();
    super.dispose();
  }
}
