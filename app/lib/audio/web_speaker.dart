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

  double _loopStart = 0;
  int _loopLength = 0;

  @override
  Future<void> loop(Float32List samples) async {
    await _ctx.resume().toDart;
    _loop?.stop();
    _loopStart = _ctx.currentTime;
    _loopLength = samples.length;
    _loop = _source(samples)
      ..loop = true
      ..start();
  }

  double get _loopSeconds => _loopLength / _ctx.sampleRate;

  @override
  Future<void> replaceLoop(Float32List samples) async {
    final old = _loop;
    if (old == null || samples.length != _loopLength || _loopLength == 0) return loop(samples);
    final offset = (_ctx.currentTime - _loopStart) % _loopSeconds;
    final next = _source(samples)..loop = true;
    next.start(0, offset);
    _loopStart = _ctx.currentTime - offset;
    _loop = next;
    old.stop();
  }

  @override
  Future<int?> loopPosition() async {
    if (_loop == null || _loopLength == 0) return null;
    final t = (_ctx.currentTime - _loopStart) % _loopSeconds;
    return (t * _ctx.sampleRate).floor();
  }

  @override
  Future<void> stopLoop() async {
    _loop?.stop();
    _loop = null;
  }
}
