import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'mic.dart';

/// The browser's microphone, for the web preview.
///
/// Uses the Web Audio API. Echo cancellation, noise suppression and automatic
/// gain are turned off, since they bend the sound of a guitar string.
class WebMic implements SampleSource {
  WebMic() : _context = web.AudioContext();

  final web.AudioContext _context;
  web.MediaStream? _stream;
  bool _denied = false;

  @override
  int get sampleRate => _context.sampleRate.round();

  @override
  Future<MicPermission> permission() async {
    if (_stream != null) return MicPermission.granted;
    if (_denied) return MicPermission.notGranted;
    try {
      final status = await web.window.navigator.permissions
          .query({'name': 'microphone'}.jsify() as JSObject)
          .toDart;
      return switch (status.state) {
        'granted' => MicPermission.granted,
        // A browser has no settings page to send people to, so a denied
        // microphone stays a button that asks again.
        'denied' => MicPermission.notGranted,
        _ => MicPermission.notGranted,
      };
    } catch (_) {
      // Some browsers can't be asked about the microphone without prompting.
      return MicPermission.notGranted;
    }
  }

  @override
  Future<MicPermission> requestPermission() async {
    try {
      await _open();
      return MicPermission.granted;
    } catch (_) {
      _denied = true;
      return MicPermission.notGranted;
    }
  }

  /// Browsers have no settings page to open; the site's microphone setting
  /// lives in the address bar.
  @override
  Future<void> openSettings() async {}

  Future<web.MediaStream> _open() async {
    final existing = _stream;
    if (existing != null) return existing;
    final constraints =
        {
              'audio': {
                'echoCancellation': false,
                'noiseSuppression': false,
                'autoGainControl': false,
              },
            }.jsify()
            as web.MediaStreamConstraints;
    final stream = await web.window.navigator.mediaDevices.getUserMedia(constraints).toDart;
    _stream = stream;
    return stream;
  }

  @override
  Stream<Float32List> samples() {
    web.MediaStreamAudioSourceNode? source;
    web.ScriptProcessorNode? processor;
    web.GainNode? mute;
    late final StreamController<Float32List> controller;

    void close() {
      processor?.onaudioprocess = null;
      source?.disconnect();
      processor?.disconnect();
      mute?.disconnect();
      final tracks = _stream?.getTracks().toDart ?? const [];
      for (final t in tracks) {
        t.stop();
      }
      _stream = null;
    }

    controller = StreamController<Float32List>(
      onListen: () async {
        try {
          final stream = await _open();
          await _context.resume().toDart;
          source = _context.createMediaStreamSource(stream);
          processor = _context.createScriptProcessor(2048, 1, 1);
          // The processor only runs while connected to the speakers, so send
          // it through a silent gain to avoid feedback.
          mute = _context.createGain()..gain.value = 0;
          processor!.onaudioprocess = (web.AudioProcessingEvent e) {
            final data = e.inputBuffer.getChannelData(0).toDart;
            if (!controller.isClosed) controller.add(Float32List.fromList(data));
          }.toJS;
          source!.connect(processor!);
          processor!.connect(mute!);
          mute!.connect(_context.destination);
        } catch (e) {
          if (!controller.isClosed) controller.addError(e);
        }
      },
      onCancel: close,
    );
    return controller.stream;
  }
}
