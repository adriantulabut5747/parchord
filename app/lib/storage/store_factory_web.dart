import 'package:web/web.dart' as web;

import 'store.dart';

Store createStore() => WebStore();

/// The browser's local storage, for the web preview.
class WebStore implements Store {
  static const _prefix = 'parchord.';

  @override
  Future<String?> read(String name) async => web.window.localStorage.getItem('$_prefix$name');

  @override
  Future<void> write(String name, String text) async =>
      web.window.localStorage.setItem('$_prefix$name', text);

  // Recordings are too big for local storage, so on the web preview they
  // last until the page is closed.
  final _blobs = <String, Uint8List>{};

  @override
  Future<Uint8List?> readBytes(String name) async => _blobs[name];

  @override
  Future<void> writeBytes(String name, Uint8List bytes) async => _blobs[name] = bytes;

  @override
  Future<void> delete(String name) async {
    _blobs.remove(name);
    web.window.localStorage.removeItem('$_prefix$name');
  }
}
