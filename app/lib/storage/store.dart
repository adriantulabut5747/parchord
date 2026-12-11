import 'package:flutter/services.dart';

export 'dart:typed_data' show Uint8List;

import 'store_factory_io.dart' if (dart.library.js_interop) 'store_factory_web.dart' as impl;

/// Small text files the app keeps on the phone, such as the practice log.
/// Nothing leaves the device.
abstract class Store {
  Future<String?> read(String name);
  Future<void> write(String name, String text);

  /// Recordings: whole WAV files.
  Future<Uint8List?> readBytes(String name);
  Future<void> writeBytes(String name, Uint8List bytes);
  Future<void> delete(String name);
}

/// The phone's own app storage, or the browser's on the web preview.
Store createStore() => impl.createStore();

/// The app's files folder on Android, through `MainActivity.kt`.
class PlatformStore implements Store {
  static const _channel = MethodChannel('parchord/store');

  @override
  Future<String?> read(String name) => _channel.invokeMethod<String>('read', {'name': name});

  @override
  Future<void> write(String name, String text) =>
      _channel.invokeMethod('write', {'name': name, 'text': text});

  @override
  Future<Uint8List?> readBytes(String name) =>
      _channel.invokeMethod<Uint8List>('readBytes', {'name': name});

  @override
  Future<void> writeBytes(String name, Uint8List bytes) =>
      _channel.invokeMethod('writeBytes', {'name': name, 'bytes': bytes});

  @override
  Future<void> delete(String name) => _channel.invokeMethod('delete', {'name': name});
}

/// Keeps everything in memory, for tests.
class MemoryStore implements Store {
  MemoryStore([Map<String, String>? files]) : files = {...?files};

  final Map<String, String> files;
  final Map<String, Uint8List> blobs = {};

  @override
  Future<String?> read(String name) async => files[name];

  @override
  Future<void> write(String name, String text) async => files[name] = text;

  @override
  Future<Uint8List?> readBytes(String name) async => blobs[name];

  @override
  Future<void> writeBytes(String name, Uint8List bytes) async => blobs[name] = bytes;

  @override
  Future<void> delete(String name) async {
    files.remove(name);
    blobs.remove(name);
  }
}
