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
}
