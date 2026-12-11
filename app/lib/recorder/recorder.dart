import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../audio/mic.dart';
import '../audio/speaker.dart';
import '../storage/store.dart';
import 'wav.dart';

/// One recording, kept on the phone as a WAV file.
class Take {
  const Take({
    required this.id,
    required this.name,
    required this.created,
    required this.length,
    required this.sampleRate,
    required this.peaks,
  });

  final String id;
  final String name;
  final DateTime created;
  final int length;
  final int sampleRate;

  /// A small waveform for the list.
  final List<double> peaks;

  String get file => '$id.wav';
  double get seconds => length / sampleRate;

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'created': created.toIso8601String(),
    'length': length,
    'rate': sampleRate,
    'peaks': [for (final p in peaks) (p * 100).round() / 100],
  };

  static Take? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['name'], created = j['created'];
    final length = j['length'], rate = j['rate'], peaks = j['peaks'];
    if (id is! String || !RegExp(r'^take-[0-9]{1,16}$').hasMatch(id)) return null;
    if (name is! String || created is! String || length is! int || rate is! int) return null;
    return Take(
      id: id,
      name: name,
      created: DateTime.tryParse(created) ?? DateTime(2026),
      length: length,
      sampleRate: rate,
      peaks: peaks is List ? [for (final p in peaks) (p as num).toDouble()] : const [],
    );
  }
}

enum RecorderState { idle, asking, recording, saving }

/// Records takes from the microphone, keeps them on the phone, and plays
/// them back once or round and round.
class RecorderController extends ChangeNotifier {
  RecorderController({
    required this.source,
    required this.speaker,
    required this.store,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final SampleSource source;
  final Speaker speaker;
  final Store store;
  final DateTime Function() _clock;

  static const indexFile = 'takes.json';

  /// A take stops by itself at ten minutes, which keeps files reasonable.
  static const maxSeconds = 600;

  final List<Take> _takes = [];
  List<Take> get takes => List.unmodifiable(_takes);

  RecorderState _state = RecorderState.idle;
  RecorderState get state => _state;
  bool get recording => _state == RecorderState.recording;

  MicPermission? _permission;
  MicPermission? get permission => _permission;

  final _chunks = <Float32List>[];
  int _recorded = 0;
  StreamSubscription<Float32List>? _sub;

  /// Seconds recorded so far in the take being made.
  double get recordedSeconds => _recorded / source.sampleRate;

  /// The live input level, 0 to 1, and the waveform so far (one peak for
  /// every 50 ms).
  final level = ValueNotifier<double>(0);
  final livePeaks = ValueNotifier<List<double>>(const []);
  double _peakAcc = 0;
  int _peakCount = 0;

  String? _playingId;
  bool _looping = false;
  DateTime? _playStarted;
  Timer? _playEnd;

  String? get playingId => _playingId;
  bool get looping => _looping;

  DateTime get now => _clock();

  /// How far through the playing take we are, 0 to 1.
  double get playProgress {
    final id = _playingId, started = _playStarted;
    if (id == null || started == null) return 0;
    final take = _takes.firstWhere((t) => t.id == id, orElse: () => _takes.first);
    final t = _clock().difference(started).inMicroseconds / 1e6;
    return (t / take.seconds) % 1;
  }

  Future<void> load() async {
    try {
      final text = await store.read(indexFile);
      if (text != null) {
        final list = jsonDecode(text);
        if (list is List) {
          for (final j in list) {
            final t = Take.fromJson(j);
            if (t != null) _takes.add(t);
          }
        }
      }
    } catch (_) {}
    if (_disposed) return;
    notifyListeners();
  }

  Future<void> _saveIndex() async {
    try {
      await store.write(indexFile, jsonEncode([for (final t in _takes) t.toJson()]));
    } catch (_) {}
  }

  /// Starts a take, asking for the microphone first if needed.
  Future<void> record() async {
    if (_state != RecorderState.idle) return;
    await stopPlaying();
    _state = RecorderState.asking;
    notifyListeners();
    var p = await source.permission();
    if (p != MicPermission.granted && p != MicPermission.blocked) {
      p = await source.requestPermission();
    }
    _permission = p;
    if (_disposed) return;
    if (p != MicPermission.granted) {
      _state = RecorderState.idle;
      notifyListeners();
      return;
    }
    _chunks.clear();
    _recorded = 0;
    _peakAcc = 0;
    _peakCount = 0;
    livePeaks.value = const [];
    _state = RecorderState.recording;
    notifyListeners();
    _sub = source.samples().listen(_onSamples, onError: (_) => stop());
  }

  void _onSamples(Float32List chunk) {
    if (!recording) return;
    _chunks.add(Float32List.fromList(chunk));
    _recorded += chunk.length;
    var m = 0.0;
    for (final v in chunk) {
      final a = v.abs();
      if (a > m) m = a;
    }
    level.value = math.max(m, level.value * 0.8);
    // One waveform column every 50 ms.
    final per = source.sampleRate ~/ 20;
    for (final v in chunk) {
      final a = v.abs();
      if (a > _peakAcc) _peakAcc = a;
      if (++_peakCount >= per) {
        livePeaks.value = [...livePeaks.value, _peakAcc];
        _peakAcc = 0;
        _peakCount = 0;
      }
    }
    if (recordedSeconds >= maxSeconds) {
      stop();
    } else {
      notifyListeners();
    }
  }

  /// Ends the take and saves it. A take under half a second is dropped.
  Future<Take?> stop() async {
    if (!recording) return null;
    final sub = _sub;
    _sub = null;
    // Show it's done straight away; the microphone lets go in the background.
    _state = RecorderState.saving;
    level.value = 0;
    notifyListeners();
    unawaited(sub?.cancel());
    final all = Float32List(_recorded);
    var at = 0;
    for (final c in _chunks) {
      all.setAll(at, c);
      at += c.length;
    }
    _chunks.clear();
    if (all.length < source.sampleRate ~/ 2) {
      _state = RecorderState.idle;
      notifyListeners();
      return null;
    }
    final now = _clock();
    final take = Take(
      id: 'take-${now.microsecondsSinceEpoch}',
      name: 'Take ${_nextNumber()}',
      created: now,
      length: all.length,
      sampleRate: source.sampleRate,
      peaks: peaksOf(all, 48),
    );
    try {
      await store.writeBytes(take.file, encodeWav(all, source.sampleRate));
      _takes.insert(0, take);
      await _saveIndex();
    } catch (_) {}
    _state = RecorderState.idle;
    if (!_disposed) notifyListeners();
    return take;
  }

  int _nextNumber() {
    var n = 0;
    for (final t in _takes) {
      final m = RegExp(r'^Take (\d+)$').firstMatch(t.name);
      if (m != null) n = math.max(n, int.parse(m.group(1)!));
    }
    return n + 1;
  }

  /// Plays a take from the start. With [loop] it goes round until stopped.
  Future<void> play(Take take, {bool loop = false}) async {
    if (recording) return;
    final bytes = await store.readBytes(take.file);
    final wav = bytes == null ? null : decodeWav(bytes);
    if (wav == null || _disposed) return;
    final samples = resample(wav.samples, wav.sampleRate, speaker.sampleRate);
    _playEnd?.cancel();
    // The speaker's loop can be stopped at any moment, so a take plays as a
    // loop and is stopped at its end when it isn't looping.
    try {
      await speaker.loop(samples);
    } catch (_) {}
    _playingId = take.id;
    _looping = loop;
    _playStarted = _clock();
    if (!loop) {
      _playEnd = Timer(
        Duration(microseconds: (samples.length / speaker.sampleRate * 1e6).round()),
        () => stopPlaying(),
      );
    }
    notifyListeners();
  }

  /// Turns looping on or off for the take that's playing.
  void setLooping(bool loop) {
    final id = _playingId;
    if (id == null || loop == _looping) return;
    _looping = loop;
    _playEnd?.cancel();
    if (!loop) {
      final take = _takes.firstWhere((t) => t.id == id);
      final left = (1 - playProgress) * take.seconds;
      _playEnd = Timer(Duration(microseconds: (left * 1e6).round()), () => stopPlaying());
    }
    notifyListeners();
  }

  Future<void> stopPlaying() async {
    _playEnd?.cancel();
    _playEnd = null;
    if (_playingId == null) return;
    _playingId = null;
    _playStarted = null;
    try {
      await speaker.stopLoop();
    } catch (_) {}
    if (!_disposed) notifyListeners();
  }

  /// Takes a take out of the list. Its file stays until [forget], so the
  /// screen can offer to undo.
  Future<int> remove(Take take) async {
    if (_playingId == take.id) await stopPlaying();
    final i = _takes.indexWhere((t) => t.id == take.id);
    if (i < 0) return -1;
    _takes.removeAt(i);
    notifyListeners();
    await _saveIndex();
    return i;
  }

  Future<void> restore(Take take, int index) async {
    _takes.insert(index.clamp(0, _takes.length), take);
    notifyListeners();
    await _saveIndex();
  }

  /// Deletes a removed take's file for good.
  Future<void> forget(Take take) async {
    if (_takes.any((t) => t.id == take.id)) return;
    try {
      await store.delete(take.file);
    } catch (_) {}
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _playEnd?.cancel();
    if (_playingId != null) speaker.stopLoop().catchError((_) {});
    _playingId = null;
    _state = RecorderState.idle;
    level.dispose();
    livePeaks.dispose();
    super.dispose();
  }
}
