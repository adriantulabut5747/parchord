import 'package:flutter/services.dart';

import 'store_factory_io.dart' if (dart.library.js_interop) 'store_factory_web.dart' as impl;

/// Small text files the app keeps on the phone, such as the practice log.
/// Nothing leaves the device.
abstract class Store {
  Future<String?> read(String name);
  Future<void> write(String name, String text);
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
}

/// Keeps everything in memory, for tests.
class MemoryStore implements Store {
  MemoryStore([Map<String, String>? files]) : files = {...?files};

  final Map<String, String> files;

  @override
  Future<String?> read(String name) async => files[name];

  @override
  Future<void> write(String name, String text) async => files[name] = text;
}
