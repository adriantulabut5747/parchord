// Runs parchord's own pitch detector and tuner on recorded or generated test
// signals, for comparing against reference pitch detectors.
//
// Run from app/ (tool/tuner_bench/README.md has the whole comparison):
//   BENCH_DIR=/path/to/signals flutter test tool/tuner_bench_test.dart
//
// BENCH_DIR holds manifest.json (a list of {name, sr, n}) and one
// float32 little-endian mono file per signal, named "<name>.raw". The test
// writes parchord.json next to them with, for every signal:
//  - yin: one [time, frequency or null, clarity] per analysis, straight from
//    Yin.detect on a 2048-sample buffer every 1024 samples, the same buffer
//    and hop the tuner uses;
//  - tuner: one [time, frequency or null] per analysis from TunerController,
//    which adds the clarity gate, median filter and smoothing the screen
//    shows (frequency is null while the tuner shows nothing or a held note).
// Times are seconds at the end of the buffer, when the reading is available.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parchord/audio/mic.dart';
import 'package:parchord/pitch/yin.dart';
import 'package:parchord/tuner/tuner_controller.dart';

class _Source implements SampleSource {
  _Source(this.sampleRate);

  @override
  final int sampleRate;

  @override
  Future<MicPermission> permission() async => MicPermission.granted;

  @override
  Future<MicPermission> requestPermission() async => MicPermission.granted;

  @override
  Future<void> openSettings() async {}

  @override
  Stream<Float32List> samples() => const Stream.empty();
}

void main() {
  test('tuner bench', () {
    final dir = Platform.environment['BENCH_DIR'];
    if (dir == null) {
      markTestSkipped('Set BENCH_DIR to a folder of test signals.');
      return;
    }
    final manifest = jsonDecode(File('$dir/manifest.json').readAsStringSync()) as List;
    final out = <String, Object>{};
    for (final entry in manifest.cast<Map<String, dynamic>>()) {
      final name = entry['name'] as String;
      final sr = entry['sr'] as int;
      final bytes = File('$dir/$name.raw').readAsBytesSync();
      final samples = bytes.buffer.asFloat32List(bytes.offsetInBytes, bytes.lengthInBytes ~/ 4);

      final yin = Yin(sampleRate: sr, bufferSize: 2048);
      final yinRows = <List<Object?>>[];
      final sw = Stopwatch();
      var calls = 0;
      for (var end = 2048; end <= samples.length; end += 1024) {
        sw.start();
        final e = yin.detect(Float32List.sublistView(samples, end - 2048, end));
        sw.stop();
        calls++;
        yinRows.add([end / sr, e?.frequency, e?.clarity]);
      }

      var now = DateTime(2026);
      final tuner = TunerController(source: _Source(sr), haptics: false, clock: () => now)
        ..setChromatic(true);
      final tunerRows = <List<Object?>>[];
      var fed = 0;
      while (fed + 1024 <= samples.length) {
        fed += 1024;
        now = DateTime(2026).add(Duration(microseconds: (fed / sr * 1e6).round()));
        // A benchmark is a test in all but folder.
        // ignore: invalid_use_of_visible_for_testing_member
        tuner.addSamples(Float32List.sublistView(samples, fed - 1024, fed));
        if (fed >= 2048) {
          final r = tuner.reading;
          double? f;
          if (r != null && tuner.isHearing) {
            f = r.note.frequency() * math.pow(2, r.cents / 1200);
          }
          tunerRows.add([fed / sr, f]);
        }
      }
      tuner.dispose();
      out[name] = {
        'yin': yinRows,
        'tuner': tunerRows,
        'us_per_call': sw.elapsedMicroseconds / calls,
      };
    }
    File('$dir/parchord.json').writeAsStringSync(jsonEncode(out));
  });
}
