import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../storage/store.dart';
import 'tools.dart';

/// The Menu's recent tools and favourites, kept on the phone.
class MenuPrefs extends ChangeNotifier {
  MenuPrefs({required this.store});

  final Store store;

  static const fileName = 'menu.json';

  /// How many recent tools the Menu shows.
  static const maxRecent = 4;

  /// Favourites before the player picks any: the three everyday tools.
  static const defaultFavourites = [ToolId.tuner, ToolId.chords, ToolId.metronome];

  final List<ToolId> _recent = [];
  final List<ToolId> _favourites = [...defaultFavourites];
  bool _disposed = false;

  /// Newest first.
  List<ToolId> get recent => List.unmodifiable(_recent);
  List<ToolId> get favourites => List.unmodifiable(_favourites);
  bool isFavourite(ToolId t) => _favourites.contains(t);

  Future<void> load() async {
    try {
      final text = await store.read(fileName);
      if (text != null && text.isNotEmpty) _decode(text);
    } catch (_) {
      // A missing or damaged file keeps the defaults.
    }
    if (_disposed) return;
    notifyListeners();
  }

  void _decode(String text) {
    final json = jsonDecode(text);
    if (json is! Map) return;
    List<ToolId> ids(Object? list) => [
      if (list is List)
        for (final n in list)
          if (n is String && ToolId.byName(n) != null) ToolId.byName(n)!,
    ];
    final recent = ids(json['recent']).toSet().take(maxRecent);
    _recent
      ..clear()
      ..addAll(recent);
    if (json['favourites'] is List) {
      _favourites
        ..clear()
        ..addAll(ids(json['favourites']).toSet());
    }
  }

  Future<void> _save() async {
    try {
      await store.write(
        fileName,
        jsonEncode({
          'recent': [for (final t in _recent) t.name],
          'favourites': [for (final t in _favourites) t.name],
        }),
      );
    } catch (_) {
      // Losing the recents is no reason to stop the music.
    }
  }

  /// A tool was opened: it moves to the front of the recents.
  void opened(ToolId tool) {
    if (tool.soon) return;
    if (_recent.isNotEmpty && _recent.first == tool) return;
    _recent
      ..remove(tool)
      ..insert(0, tool);
    if (_recent.length > maxRecent) _recent.removeRange(maxRecent, _recent.length);
    notifyListeners();
    _save();
  }

  void toggleFavourite(ToolId tool) {
    if (!_favourites.remove(tool)) _favourites.add(tool);
    notifyListeners();
    _save();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
