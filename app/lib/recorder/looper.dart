import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../audio/mic.dart';
import '../audio/speaker.dart';
import 'wav.dart';

enum LooperState {
  /// Nothing recorded yet.
  empty,

  /// Waiting on the microphone permission.
  asking,

  /// Recording the first pass, which sets the loop's length.
  recording,

  /// Playing the loop.
  playing,

  /// Playing and recording a new layer on top.
  overdubbing,

  /// Stopped, with a loop ready to play again.
  stopped,
}

/// A loop pedal: one press records, the next closes the loop and plays it,
/// the next records a layer on top, and so on.
class Looper extends ChangeNotifier {
  Looper({required this.source, required this.speaker});

  final SampleSource source;
  final Speaker speaker;

  /// The longest first pass, in seconds.
  static const maxSeconds = 60;

  LooperState _state = LooperState.empty;
  LooperState get state => _state;

  MicPermission? _permission;
  MicPermission? get permission => _permission;

  /// The layers, at the speaker's sample rate; the first sets the length.
  final List<Float32List> _layers = [];
  int get layerCount => _layers.length;
  int get length => _layers.isEmpty ? 0 : _layers.first.length;
  double get seconds => length / speaker.sampleRate;

  /// How much earlier than it arrives a new layer is laid down, to make up
  /// for the time sound takes to go out of the speaker and back into the
  /// microphone. Phones differ, so it can be nudged.
  int _latencyMs = 150;
  int get latencyMs => _latencyMs;

  StreamSubscription<Float32List>? _sub;
  final _first = <Float32List>[];
  int _firstLength = 0;

  Float32List? _dub;
  int _dubStart = 0;
  int _dubWritten = 0;

  final level = ValueNotifier<double>(0);

  /// Seconds into the first pass while it records.
  double get recordedSeconds => _firstLength / source.sampleRate;

  /// How far a layer being recorded has got, 0 to 1.
  double get dubProgress => _dub == null || length == 0 ? 0 : _dubWritten / length;

  void setLatency(int ms) {
    if (_disposed) return;
    _latencyMs = ms.clamp(0, 400);
    notifyListeners();
  }

  /// The footswitch.
  Future<void> press() async {
    if (_disposed) return;
    switch (_state) {
      case LooperState.empty:
        await _startFirst();
      case LooperState.recording:
        await _closeLoop();
      case LooperState.playing:
        await _startDub();
      case LooperState.overdubbing:
        await _finishDub();
      case LooperState.stopped:
        await play();
      case LooperState.asking:
        break;
    }
  }

  Future<bool> _mic() async {
    var p = await source.permission();
    if (p != MicPermission.granted && p != MicPermission.blocked) {
      p = await source.requestPermission();
    }
    _permission = p;
    return p == MicPermission.granted;
  }

  void _listen() {
    _sub ??= source.samples().listen(_onSamples, onError: (_) => stopMic());
  }

  Future<void> stopMic() async {
    final sub = _sub;
    _sub = null;
    level.value = 0;
    // Don't hold the loop up while the microphone lets go.
    unawaited(sub?.cancel());
  }

  Future<void> _startFirst() async {
    _state = LooperState.asking;
    notifyListeners();
    if (!await _mic()) {
      _state = LooperState.empty;
      if (!_disposed) notifyListeners();
      return;
    }
    if (_disposed) return;
    _first.clear();
    _firstLength = 0;
    _state = LooperState.recording;
    notifyListeners();
    _listen();
  }

  void _onSamples(Float32List chunk) {
    if (_sub == null) return;
    var m = 0.0;
    for (final v in chunk) {
      if (v.abs() > m) m = v.abs();
    }
    level.value = math.max(m, level.value * 0.8);
    if (_state == LooperState.recording) {
      _first.add(Float32List.fromList(chunk));
      _firstLength += chunk.length;
      if (recordedSeconds >= maxSeconds) {
        _closeLoop();
      } else {
        notifyListeners();
      }
    } else if (_state == LooperState.overdubbing) {
      final dub = _dub!;
      final input = resample(chunk, source.sampleRate, speaker.sampleRate);
      for (final v in input) {
        if (_dubWritten >= dub.length) break;
        dub[(_dubStart + _dubWritten) % dub.length] += v;
        _dubWritten++;
      }
      if (_dubWritten >= dub.length) {
        _finishDub();
      } else {
        notifyListeners();
      }
    }
  }

  Future<void> _closeLoop() async {
    if (_state != LooperState.recording) return;
    final all = Float32List(_firstLength);
    var at = 0;
    for (final c in _first) {
      all.setAll(at, c);
      at += c.length;
    }
    _first.clear();
    if (all.length < source.sampleRate ~/ 4) {
      // A tap and a tap: nothing to loop.
      await stopMic();
      _state = LooperState.empty;
      notifyListeners();
      return;
    }
    final base = resample(all, source.sampleRate, speaker.sampleRate);
    _fadeEdges(base);
    _layers
      ..clear()
      ..add(base);
    _state = LooperState.playing;
    notifyListeners();
    try {
      await speaker.loop(_mix());
    } catch (_) {}
  }

  /// A few milliseconds of fade at each end, so the join doesn't click.
  void _fadeEdges(Float32List s) {
    final n = math.min(s.length ~/ 4, (speaker.sampleRate * 0.006).round());
    for (var i = 0; i < n; i++) {
      final g = i / n;
      s[i] *= g;
      s[s.length - 1 - i] *= g;
    }
  }

  Future<void> _startDub() async {
    if (_state != LooperState.playing) return;
    if (!await _mic()) {
      if (!_disposed) notifyListeners();
      return;
    }
    int? pos;
    try {
      pos = await speaker.loopPosition();
    } catch (_) {}
    if (_disposed || _state != LooperState.playing) return;
    final latency = (_latencyMs / 1000 * speaker.sampleRate).round();
    _dub = Float32List(length);
    _dubStart = ((pos ?? 0) - latency) % length;
    _dubWritten = 0;
    _state = LooperState.overdubbing;
    notifyListeners();
    _listen();
  }

  Future<void> _finishDub() async {
    if (_state != LooperState.overdubbing) return;
    final dub = _dub!;
    _dub = null;
    _state = LooperState.playing;
    await stopMic();
    // A layer stopped straight after it started is a slip of the foot.
    if (_dubWritten > speaker.sampleRate ~/ 20) {
      _layers.add(dub);
      try {
        await speaker.replaceLoop(_mix());
      } catch (_) {}
    }
    if (!_disposed) notifyListeners();
  }

  /// Takes off the last layer. With only the first pass left, it clears.
  Future<void> undo() async {
    if (_disposed) return;
    if (_state == LooperState.overdubbing) {
      // Throw away the layer being recorded.
      _dub = null;
      _state = LooperState.playing;
      await stopMic();
      notifyListeners();
      return;
    }
    if (_layers.length <= 1) return clear();
    _layers.removeLast();
    notifyListeners();
    if (_state == LooperState.playing) {
      try {
        await speaker.replaceLoop(_mix());
      } catch (_) {}
    }
  }

  Future<void> play() async {
    if (_disposed) return;
    if (_layers.isEmpty || _state == LooperState.playing) return;
    _state = LooperState.playing;
    notifyListeners();
    try {
      await speaker.loop(_mix());
    } catch (_) {}
  }

  Future<void> stop() async {
    if (_disposed) return;
    if (_state == LooperState.overdubbing) await _finishDub();
    if (_state == LooperState.recording) await _closeLoop();
    if (_state != LooperState.playing) return;
    _state = LooperState.stopped;
    notifyListeners();
    try {
      await speaker.stopLoop();
    } catch (_) {}
  }

  Future<void> clear() async {
    if (_disposed) return;
    final was = _state;
    await stopMic();
    _layers.clear();
    _first.clear();
    _firstLength = 0;
    _dub = null;
    _state = LooperState.empty;
    notifyListeners();
    if (was == LooperState.playing || was == LooperState.overdubbing) {
      try {
        await speaker.stopLoop();
      } catch (_) {}
    }
  }

  /// All layers summed, kept off the ceiling with a soft limiter.
  Float32List _mix() {
    final out = Float32List(length);
    for (final layer in _layers) {
      for (var i = 0; i < out.length; i++) {
        out[i] += layer[i];
      }
    }
    for (var i = 0; i < out.length; i++) {
      final v = out[i];
      out[i] = v / (1 + v.abs() * 0.5);
    }
    return out;
  }

  /// The loop as one sound, for tests and for saving.
  Float32List get mix => _mix();

  bool _disposed = false;

  // The pedal can stop the looper as the app closes, after a stop or clear
  // that was already waiting on the microphone or speaker.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    if (_state == LooperState.playing || _state == LooperState.overdubbing) {
      speaker.stopLoop().catchError((_) {});
    }
    level.dispose();
    super.dispose();
  }
}
