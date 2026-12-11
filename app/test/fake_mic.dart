import 'dart:async';
import 'dart:typed_data';

import 'package:parchord/audio/mic.dart';

class FakeMic implements SampleSource {
  FakeMic({this.initial = MicPermission.granted, this.afterRequest = MicPermission.granted});

  MicPermission initial;
  MicPermission afterRequest;
  final controller = StreamController<Float32List>.broadcast();
  int listens = 0;
  int settingsOpened = 0;

  @override
  int get sampleRate => 44100;

  @override
  Future<MicPermission> permission() async => initial;

  @override
  Future<MicPermission> requestPermission() async => initial = afterRequest;

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Stream<Float32List> samples() {
    listens++;
    return controller.stream;
  }
}
