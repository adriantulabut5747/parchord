import 'dart:async';

import 'package:flutter/services.dart';

/// A song picked from the phone and copied into the app, ready to split.
class PickedSong {
  const PickedSong({required this.path, required this.title});

  final String path;
  final String title;
}

/// A song that has been split into its four stems.
class SplitSong {
  const SplitSong({
    required this.id,
    required this.title,
    required this.seconds,
    required this.created,
    this.bytes = 0,
    this.peaks,
  });

  factory SplitSong.fromMap(Map<Object?, Object?> m) => SplitSong(
    id: m['id']! as String,
    title: (m['title'] as String?) ?? 'Song',
    seconds: (m['seconds'] as num?)?.toDouble() ?? 0,
    created: DateTime.fromMillisecondsSinceEpoch((m['created'] as num?)?.toInt() ?? 0),
    bytes: (m['bytes'] as num?)?.toInt() ?? 0,
    peaks: _peaks(m['peaks']),
  );

  static const _order = ['drums', 'bass', 'other', 'vocals'];

  static List<List<double>>? _peaks(Object? raw) {
    if (raw is! Map) return null;
    final out = <List<double>>[];
    for (final stem in _order) {
      final list = raw[stem];
      if (list is! List) return null;
      out.add([for (final v in list) ((v as num?)?.toDouble() ?? 0) / 1000]);
    }
    return out;
  }

  final String id;
  final String title;
  final double seconds;
  final DateTime created;

  /// Space the four stems take on the phone.
  final int bytes;

  /// The loudest moment in each slice of the song, 0 to 1, for each stem in
  /// the order drums, bass, other, vocals. Null for songs split before the
  /// app kept them.
  final List<List<double>>? peaks;
}

/// Where the stem player is.
class PlayerState {
  const PlayerState({required this.position, required this.playing, required this.frames});

  /// Frames at 44.1 kHz.
  final int position;
  final bool playing;
  final int frames;
}

/// The splitter on the phone: the model, splitting songs and playing their
/// stems back.
///
/// Android runs it in `SplitterChannel.kt`; the web preview has none, and
/// tests pass a [FakeSplitterEngine].
abstract class SplitterEngine {
  /// Download and split progress, as maps with a `type`.
  Stream<Map<Object?, Object?>> get events;

  Future<Map<Object?, Object?>> modelStatus();
  Future<void> downloadModel();
  Future<void> cancelDownload();
  Future<void> deleteModel();

  /// Opens the phone's file picker. Null when nothing was picked.
  Future<PickedSong?> pickSong();

  /// Starts splitting in the background. Returns the new song's id, or null
  /// when a split is already running.
  Future<String?> startSplit(PickedSong song);
  Future<void> cancelSplit();

  /// Whether a split is running, and how the last one ended.
  Future<Map<Object?, Object?>> splitStatus();
  Future<void> clearSplitStatus();

  Future<List<SplitSong>> listSplits();
  Future<void> deleteSplit(String id);

  /// Opens a song's stems and returns its length in frames.
  Future<int> playerLoad(String id);
  Future<void> playerPlay();
  Future<void> playerPause();
  Future<void> playerSeek(int frame);

  /// Loops between two frames; -1 for both turns the loop off.
  Future<void> playerLoop(int start, int end);

  /// How loud each stem plays, in the order drums, bass, other, vocals.
  Future<void> playerGains(List<double> gains);
  Future<PlayerState> playerState();
  Future<void> playerRelease();
}

/// The Android app's splitter, through `SplitterChannel.kt`.
class PlatformSplitterEngine implements SplitterEngine {
  static const _channel = MethodChannel('parchord/splitter');
  static const _events = EventChannel('parchord/splitter/events');

  @override
  late final Stream<Map<Object?, Object?>> events = _events.receiveBroadcastStream().map(
    (e) => (e as Map<Object?, Object?>?) ?? const {},
  );

  Future<Map<Object?, Object?>> _map(String method) async =>
      (await _channel.invokeMethod<Map<Object?, Object?>>(method)) ?? const {};

  @override
  Future<Map<Object?, Object?>> modelStatus() => _map('modelStatus');

  @override
  Future<void> downloadModel() => _channel.invokeMethod('downloadModel');

  @override
  Future<void> cancelDownload() => _channel.invokeMethod('cancelDownload');

  @override
  Future<void> deleteModel() => _channel.invokeMethod('deleteModel');

  @override
  Future<PickedSong?> pickSong() async {
    final m = await _channel.invokeMethod<Map<Object?, Object?>>('pickSong');
    if (m == null) return null;
    return PickedSong(path: m['path']! as String, title: (m['title'] as String?) ?? 'Song');
  }

  @override
  Future<String?> startSplit(PickedSong song) =>
      _channel.invokeMethod<String>('startSplit', {'path': song.path, 'title': song.title});

  @override
  Future<void> cancelSplit() => _channel.invokeMethod('cancelSplit');

  @override
  Future<Map<Object?, Object?>> splitStatus() => _map('splitStatus');

  @override
  Future<void> clearSplitStatus() => _channel.invokeMethod('clearSplitStatus');

  @override
  Future<List<SplitSong>> listSplits() async {
    final list = await _channel.invokeMethod<List<Object?>>('listSplits') ?? const [];
    return [for (final m in list) SplitSong.fromMap(m! as Map<Object?, Object?>)];
  }

  @override
  Future<void> deleteSplit(String id) => _channel.invokeMethod('deleteSplit', {'id': id});

  @override
  Future<int> playerLoad(String id) async =>
      (await _channel.invokeMethod<num>('playerLoad', {'id': id}))?.toInt() ?? 0;

  @override
  Future<void> playerPlay() => _channel.invokeMethod('playerPlay');

  @override
  Future<void> playerPause() => _channel.invokeMethod('playerPause');

  @override
  Future<void> playerSeek(int frame) => _channel.invokeMethod('playerSeek', {'frame': frame});

  @override
  Future<void> playerLoop(int start, int end) =>
      _channel.invokeMethod('playerLoop', {'start': start, 'end': end});

  @override
  Future<void> playerGains(List<double> gains) =>
      _channel.invokeMethod('playerGains', {'gains': gains});

  @override
  Future<PlayerState> playerState() async {
    final m = await _map('playerState');
    return PlayerState(
      position: (m['position'] as num?)?.toInt() ?? 0,
      playing: m['playing'] == true,
      frames: (m['frames'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<void> playerRelease() => _channel.invokeMethod('playerRelease');
}

/// A splitter that does nothing on its own: tests send its events by hand
/// and read back what it was asked.
class FakeSplitterEngine implements SplitterEngine {
  FakeSplitterEngine({this.modelReady = false, List<SplitSong>? songs}) : songs = songs ?? [];

  final _controller = StreamController<Map<Object?, Object?>>.broadcast();
  bool modelReady;
  bool downloading = false;
  bool running = false;
  final List<SplitSong> songs;
  PickedSong? nextPick = const PickedSong(path: '/cache/song.mp3', title: 'Wonderwall');
  Map<Object?, Object?>? last;
  final calls = <String>[];
  List<double> gains = const [1, 1, 1, 1];
  int position = 0;
  bool playing = false;
  int frames = 0;
  (int, int) loop = (-1, -1);

  /// Sends an event as the phone would.
  void send(Map<Object?, Object?> event) => _controller.add(event);

  @override
  Stream<Map<Object?, Object?>> get events => _controller.stream;

  @override
  Future<Map<Object?, Object?>> modelStatus() async => {
    'ready': modelReady,
    'downloading': downloading,
    'received': modelReady ? 165612636 : 0,
    'total': 165612636,
  };

  @override
  Future<void> downloadModel() async {
    calls.add('downloadModel');
    downloading = true;
  }

  @override
  Future<void> cancelDownload() async {
    calls.add('cancelDownload');
    downloading = false;
  }

  @override
  Future<void> deleteModel() async {
    calls.add('deleteModel');
    modelReady = false;
  }

  @override
  Future<PickedSong?> pickSong() async {
    calls.add('pickSong');
    return nextPick;
  }

  @override
  Future<String?> startSplit(PickedSong song) async {
    calls.add('startSplit ${song.title}');
    if (running) return null;
    running = true;
    return 'song-${songs.length + 1}';
  }

  @override
  Future<void> cancelSplit() async {
    calls.add('cancelSplit');
    running = false;
  }

  @override
  Future<Map<Object?, Object?>> splitStatus() async => {'running': running, 'last': last};

  @override
  Future<void> clearSplitStatus() async => last = null;

  @override
  Future<List<SplitSong>> listSplits() async => List.of(songs);

  @override
  Future<void> deleteSplit(String id) async {
    calls.add('deleteSplit $id');
    songs.removeWhere((s) => s.id == id);
  }

  @override
  Future<int> playerLoad(String id) async {
    calls.add('playerLoad $id');
    final song = songs.firstWhere((s) => s.id == id);
    frames = (song.seconds * 44100).round();
    position = 0;
    playing = false;
    return frames;
  }

  @override
  Future<void> playerPlay() async => playing = true;

  @override
  Future<void> playerPause() async => playing = false;

  @override
  Future<void> playerSeek(int frame) async => position = frame;

  @override
  Future<void> playerLoop(int start, int end) async => loop = (start, end);

  @override
  Future<void> playerGains(List<double> gains) async => this.gains = List.of(gains);

  @override
  Future<PlayerState> playerState() async =>
      PlayerState(position: position, playing: playing, frames: frames);

  @override
  Future<void> playerRelease() async {
    calls.add('playerRelease');
    playing = false;
  }
}
