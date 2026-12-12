import 'dart:async';

import 'package:flutter/foundation.dart';

import 'splitter_engine.dart';

/// Whether the splitter's model is on the phone.
enum ModelState { unknown, missing, downloading, checking, ready }

/// The four parts the model pulls apart, in the order the phone sends them.
enum Stem {
  drums('Drums', 'Drums'),
  bass('Bass', 'Bass'),
  other('Guitar & more', 'Guitar'),
  vocals('Vocals', 'Vocals');

  const Stem(this.label, this.short);

  final String label;

  /// For tight spots, like the play-along buttons.
  final String short;
}

/// How one stem sits in the mix.
class StemMix {
  double volume = 1;
  bool muted = false;
  bool solo = false;
}

/// The splitter screen's state: the model, songs that have been split, the
/// split that's running and the mixer for the open song.
class SplitterController extends ChangeNotifier {
  SplitterController({required this.engine});

  final SplitterEngine engine;
  StreamSubscription<Map<Object?, Object?>>? _sub;
  bool _disposed = false;

  /// The model is about 166 MB.
  static const modelBytes = 165612636;

  ModelState model = ModelState.unknown;
  int received = 0;
  int total = modelBytes;
  String? modelError;

  List<SplitSong> songs = const [];
  bool loaded = false;

  String? jobId;
  String jobTitle = '';
  double jobProgress = 0;
  String jobStage = 'reading';
  String? splitError;
  bool get splitting => jobId != null;

  SplitSong? open;
  int frames = 0;
  int position = 0;
  bool playing = false;
  final mix = List.generate(Stem.values.length, (_) => StemMix());

  /// The loop's start and end in frames, or null when not looping.
  int? loopStart;
  int? loopEnd;

  double get seconds => frames / 44100;
  double get positionSeconds => position / 44100;

  Future<void> init() async {
    _sub = engine.events.listen(_event);
    await Future.wait([_refreshModel(), _refreshSongs(), _resumeJob()]);
    loaded = true;
    _notify();
  }

  Future<void> _refreshModel() async {
    final s = await engine.modelStatus();
    received = (s['received'] as num?)?.toInt() ?? 0;
    total = (s['total'] as num?)?.toInt() ?? modelBytes;
    model = s['ready'] == true
        ? ModelState.ready
        : s['downloading'] == true
        ? ModelState.downloading
        : ModelState.missing;
  }

  Future<void> _refreshSongs() async {
    songs = await engine.listSplits();
  }

  /// Picks up a split that ran, or finished, while the screen was closed.
  Future<void> _resumeJob() async {
    final s = await engine.splitStatus();
    final last = s['last'] as Map<Object?, Object?>?;
    if (s['running'] == true) {
      jobId = (last?['id'] as String?) ?? 'running';
      jobTitle = 'Your song';
      jobProgress = (last?['progress'] as num?)?.toDouble() ?? 0;
      jobStage = (last?['stage'] as String?) ?? 'reading';
    } else if (last != null && last['type'] == 'error' && last['code'] != 'cancelled') {
      splitError = _splitMessage(last['code'] as String?, last['message'] as String?);
      await engine.clearSplitStatus();
    } else if (last != null) {
      await engine.clearSplitStatus();
    }
  }

  void _event(Map<Object?, Object?> e) {
    switch (e['type']) {
      case 'model':
        model = ModelState.downloading;
        received = (e['received'] as num?)?.toInt() ?? received;
        total = (e['total'] as num?)?.toInt() ?? total;
        modelError = null;
      case 'modelChecking':
        model = ModelState.checking;
        received = total;
      case 'modelReady':
        model = ModelState.ready;
        received = total;
        modelError = null;
      case 'modelStopped':
        model = ModelState.missing;
        unawaited(_refreshModel().then((_) => _notify()));
      case 'modelError':
        model = ModelState.missing;
        modelError = _modelMessage(e['message'] as String?);
        unawaited(_refreshModel().then((_) => _notify()));
      case 'progress':
        jobId ??= e['id'] as String?;
        jobProgress = (e['progress'] as num?)?.toDouble() ?? jobProgress;
        jobStage = (e['stage'] as String?) ?? jobStage;
      case 'done':
        jobId = null;
        final id = e['id'] as String?;
        unawaited(engine.clearSplitStatus());
        unawaited(
          _refreshSongs().then((_) async {
            _notify();
            final song = songs.where((s) => s.id == id).firstOrNull;
            if (song != null && open == null) await openSong(song);
          }),
        );
      case 'error':
        jobId = null;
        unawaited(engine.clearSplitStatus());
        if (e['code'] != 'cancelled') {
          splitError = _splitMessage(e['code'] as String?, e['message'] as String?);
        }
      case 'playerPaused':
        playing = false;
    }
    _notify();
  }

  static String _modelMessage(String? message) {
    final m = message?.toLowerCase() ?? '';
    if (m.contains('match')) {
      return "The download didn't match the real model, so it was thrown away. Try again.";
    }
    if (m.contains('space')) return "There isn't enough space on the phone for the model.";
    return 'The download stopped. Check your connection and try again; it picks up where it left off.';
  }

  static String _splitMessage(String? code, String? message) => switch (code) {
    'no_model' => 'The model needs downloading first.',
    'too_short' => 'That song is too short to split.',
    'too_long' => message ?? 'That song is too long to split.',
    'unreadable' => "That file can't be read. Try an MP3, M4A, WAV or FLAC.",
    'memory' => 'The phone ran out of memory. Close other apps and try again.',
    _ => 'Something went wrong while splitting. Try again.',
  };

  Future<void> download() async {
    modelError = null;
    model = ModelState.downloading;
    _notify();
    await engine.downloadModel();
  }

  Future<void> cancelDownload() => engine.cancelDownload();

  Future<void> deleteModel() async {
    await engine.deleteModel();
    await _refreshModel();
    _notify();
  }

  /// Opens the file picker and starts splitting the song picked.
  Future<void> pickAndSplit() async {
    if (splitting || model != ModelState.ready) return;
    splitError = null;
    final PickedSong? song;
    try {
      song = await engine.pickSong();
    } catch (_) {
      splitError = "That file couldn't be opened.";
      _notify();
      return;
    }
    if (song == null) {
      _notify();
      return;
    }
    final id = await engine.startSplit(song);
    if (id == null) return;
    jobId = id;
    jobTitle = song.title;
    jobProgress = 0;
    jobStage = 'reading';
    _notify();
  }

  Future<void> cancelSplit() => engine.cancelSplit();

  void dismissError() {
    splitError = null;
    _notify();
  }

  Future<void> openSong(SplitSong song) async {
    if (open != null) await engine.playerPause();
    frames = await engine.playerLoad(song.id);
    open = song;
    position = 0;
    playing = false;
    loopStart = null;
    loopEnd = null;
    for (final m in mix) {
      m
        ..volume = 1
        ..muted = false
        ..solo = false;
    }
    await engine.playerGains(gains);
    _notify();
  }

  Future<void> closeSong() async {
    if (open == null) return;
    await engine.playerRelease();
    open = null;
    playing = false;
    _notify();
  }

  Future<void> deleteSong(SplitSong song) async {
    if (open?.id == song.id) await closeSong();
    await engine.deleteSplit(song.id);
    await _refreshSongs();
    _notify();
  }

  Future<void> togglePlay() async {
    if (open == null) return;
    if (playing) {
      await engine.playerPause();
      playing = false;
    } else {
      if (position >= frames - 1 && loopStart == null) await seek(0);
      await engine.playerPlay();
      playing = true;
    }
    _notify();
  }

  /// Moves to [fraction] of the song, from 0 to 1.
  Future<void> seek(double fraction) async {
    position = (fraction.clamp(0, 1) * frames).round().clamp(0, frames);
    await engine.playerSeek(position);
    _notify();
  }

  /// Jumps back or forward by [seconds].
  Future<void> nudge(double seconds) =>
      seek(frames == 0 ? 0 : (position + seconds * 44100) / frames);

  /// Reads where the player is. The screen calls this while it plays.
  Future<void> refreshPosition() async {
    if (open == null) return;
    final s = await engine.playerState();
    position = s.position;
    playing = s.playing;
    _notify();
  }

  /// The first tap marks where the loop starts, the second where it ends,
  /// the third turns it off.
  Future<void> tapLoop() async {
    if (loopStart != null && loopEnd != null) {
      loopStart = null;
      loopEnd = null;
      await engine.playerLoop(-1, -1);
    } else if (loopStart == null) {
      loopStart = position;
    } else {
      final start = loopStart!;
      if (position - start < 44100 ~/ 2) {
        // Less than half a second: start again from here.
        loopStart = position;
      } else {
        loopEnd = position;
        await engine.playerLoop(start, position);
        await engine.playerSeek(start);
        position = start;
      }
    }
    _notify();
  }

  /// What each stem plays at, in the phone's order.
  List<double> get gains {
    final anySolo = mix.any((m) => m.solo);
    return [
      for (final m in mix)
        if (anySolo ? !m.solo : m.muted) 0.0 else m.volume,
    ];
  }

  Future<void> setVolume(Stem stem, double volume) async {
    mix[stem.index].volume = volume.clamp(0, 1);
    _notify();
    await engine.playerGains(gains);
  }

  Future<void> toggleMute(Stem stem) async {
    final m = mix[stem.index];
    m.muted = !m.muted;
    _notify();
    await engine.playerGains(gains);
  }

  Future<void> toggleSolo(Stem stem) async {
    final m = mix[stem.index];
    m.solo = !m.solo;
    _notify();
    await engine.playerGains(gains);
  }

  /// One tap to practise along: everything but this stem plays.
  Future<void> playAlongWithout(Stem stem) async {
    for (final s in Stem.values) {
      mix[s.index]
        ..solo = false
        ..muted = s == stem;
    }
    _notify();
    await engine.playerGains(gains);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_sub?.cancel());
    if (open != null) unawaited(engine.playerRelease());
    super.dispose();
  }
}
