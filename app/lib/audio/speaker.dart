import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Plays sound the app makes itself: strummed chords, metronome clicks.
///
/// Samples are mono floats from -1 to 1. The app uses the platform speaker;
/// tests pass a [SilentSpeaker].
abstract class Speaker {
  int get sampleRate;

  /// Plays a sound once. Sounds that overlap are mixed.
  Future<void> play(Float32List samples);

  /// Plays [samples] over and over with no gap until [stopLoop], replacing
  /// any loop already playing. Used for the metronome, so every beat lands on
  /// the sample.
  Future<void> loop(Float32List samples);

  Future<void> stopLoop();

  /// Swaps the playing loop for [samples] without losing its place, when
  /// they're the same length; otherwise starts [samples] as a new loop.
  Future<void> replaceLoop(Float32List samples);

  /// How far into the loop playback is, in samples, or null when no loop
  /// plays.
  Future<int?> loopPosition();
}

/// The phone's speaker, through `MainActivity.kt` on Android.
class PlatformSpeaker implements Speaker {
  static const _channel = MethodChannel('parchord/speaker');

  @override
  int get sampleRate => 44100;

  @override
  Future<void> play(Float32List samples) =>
      _channel.invokeMethod('play', {'samples': samples, 'sampleRate': sampleRate});

  @override
  Future<void> loop(Float32List samples) =>
      _channel.invokeMethod('loop', {'samples': samples, 'sampleRate': sampleRate});

  @override
  Future<void> stopLoop() => _channel.invokeMethod('stopLoop');

  @override
  Future<void> replaceLoop(Float32List samples) =>
      _channel.invokeMethod('replaceLoop', {'samples': samples, 'sampleRate': sampleRate});

  @override
  Future<int?> loopPosition() async {
    final p = await _channel.invokeMethod<int>('loopPosition');
    return p == null || p < 0 ? null : p;
  }
}

/// Makes no sound and remembers what it was asked to play.
class SilentSpeaker implements Speaker {
  final played = <Float32List>[];
  Float32List? looping;

  @override
  int get sampleRate => 44100;

  @override
  Future<void> play(Float32List samples) async => played.add(samples);

  @override
  Future<void> loop(Float32List samples) async => looping = samples;

  @override
  Future<void> stopLoop() async => looping = null;

  @override
  Future<void> replaceLoop(Float32List samples) async => looping = samples;

  /// What [loopPosition] answers; tests move it by hand.
  int position = 0;

  @override
  Future<int?> loopPosition() async => looping == null ? null : position % looping!.length;
}
