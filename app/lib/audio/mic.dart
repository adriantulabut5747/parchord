import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Where the microphone permission stands.
enum MicPermission {
  /// Not asked yet, or asked and turned down once.
  notGranted,

  /// Granted.
  granted,

  /// Turned down with "Don't ask again", so only system settings can grant it.
  blocked,
}

/// A source of mono audio samples in the range -1 to 1.
///
/// The app uses [PlatformMic]; tests swap in a fake.
abstract class SampleSource {
  int get sampleRate;

  Future<MicPermission> permission();

  /// Asks for the microphone, showing the system dialog when it can.
  Future<MicPermission> requestPermission();

  /// Opens this app's page in system settings.
  Future<void> openSettings();

  /// Microphone samples. Listening starts the microphone and cancelling the
  /// subscription stops it.
  Stream<Float32List> samples();
}

/// Reads the phone's microphone through `MainActivity.kt` on Android.
class PlatformMic implements SampleSource {
  PlatformMic({this.sampleRate = 44100});

  static const _methods = MethodChannel('parchord/mic');
  static const _events = EventChannel('parchord/mic/samples');

  @override
  final int sampleRate;

  MicPermission _parse(Object? value) => switch (value) {
    'granted' => MicPermission.granted,
    'blocked' => MicPermission.blocked,
    _ => MicPermission.notGranted,
  };

  @override
  Future<MicPermission> permission() async =>
      _parse(await _methods.invokeMethod<String>('permission'));

  @override
  Future<MicPermission> requestPermission() async =>
      _parse(await _methods.invokeMethod<String>('requestPermission'));

  @override
  Future<void> openSettings() => _methods.invokeMethod<void>('openSettings');

  @override
  Stream<Float32List> samples() => _events
      .receiveBroadcastStream({'sampleRate': sampleRate})
      .map((event) => event as Float32List);
}
