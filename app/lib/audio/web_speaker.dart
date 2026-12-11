import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'speaker.dart';

/// The browser's speakers, for the web preview.
class WebSpeaker implements Speaker {
  web.AudioContext? _context;
  web.AudioBufferSourceNode? _loop;

  web.AudioContext get _ctx => _context ??= web.AudioContext();

  @override
  int get sampleRate => _ctx.sampleRate.round();

  web.AudioBufferSourceNode _source(Float32List samples) {
    final buffer = _ctx.createBuffer(1, samples.length, _ctx.sampleRate);
    buffer.copyToChannel(samples.toJS, 0);
    final node = _ctx.createBufferSource()..buffer = buffer;
    node.connect(_ctx.destination);
    return node;
  }

  @override
  Future<void> play(Float32List samples) async {
    await _ctx.resume().toDart;
    _source(samples).start();
  }

  @override
  Future<void> loop(Float32List samples) async {
    await _ctx.resume().toDart;
    _loop?.stop();
    _loop = _source(samples)
      ..loop = true
      ..start();
  }

  @override
  Future<void> stopLoop() async {
    _loop?.stop();
    _loop = null;
  }
}
