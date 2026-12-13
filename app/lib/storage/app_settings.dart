import 'dart:convert';

import '../chords/chord_library.dart';
import '../pitch/notes.dart';
import '../tuner/tuner_controller.dart';
import 'store.dart';

/// Keeps the settings from the hamburger on the phone: the tuning the tuner
/// opens on, the reference pitch and left-handed chord shapes. The practice
/// goal is kept by the practice log.
class AppSettings {
  AppSettings({required this.store, required this.tuner, required this.chords});

  final Store store;
  final TunerController tuner;
  final ChordLibrary chords;

  static const fileName = 'settings.json';

  String? _saved;
  bool _listening = false;

  Future<void> load() async {
    try {
      final text = await store.read(fileName);
      if (text != null && text.isNotEmpty) {
        final json = jsonDecode(text);
        if (json is Map) {
          final id = json['tuning'];
          for (final t in Tunings.all) {
            if (t.id == id && t.id != tuner.tuning.id) tuner.setTuning(t);
          }
          final a4 = json['a4'];
          if (a4 is num && a4 >= 430 && a4 <= 450) tuner.setA4(a4.toDouble());
          final lefty = json['lefty'];
          if (lefty is bool) chords.setLefty(lefty);
        }
      }
    } catch (_) {
      // A missing or damaged file keeps the defaults.
    }
    _saved = _encode();
    if (!_listening) {
      _listening = true;
      tuner.addListener(_changed);
      chords.addListener(_changed);
    }
  }

  String _encode() =>
      jsonEncode({'tuning': tuner.tuning.id, 'a4': tuner.a4, 'lefty': chords.lefty});

  void _changed() {
    final now = _encode();
    if (now == _saved) return;
    _saved = now;
    store.write(fileName, now).catchError((_) {});
  }

  void dispose() {
    if (!_listening) return;
    tuner.removeListener(_changed);
    chords.removeListener(_changed);
  }
}
