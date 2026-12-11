import 'dart:typed_data';

/// Mono 16-bit WAV, the plainest file every phone and computer can open.
Uint8List encodeWav(Float32List samples, int sampleRate) {
  final data = samples.length * 2;
  final out = ByteData(44 + data);
  void ascii(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      out.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  out.setUint32(4, 36 + data, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  out.setUint32(16, 16, Endian.little);
  out.setUint16(20, 1, Endian.little); // PCM
  out.setUint16(22, 1, Endian.little); // mono
  out.setUint32(24, sampleRate, Endian.little);
  out.setUint32(28, sampleRate * 2, Endian.little);
  out.setUint16(32, 2, Endian.little);
  out.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  out.setUint32(40, data, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    out.setInt16(44 + i * 2, v, Endian.little);
  }
  return out.buffer.asUint8List();
}

/// Reads back what [encodeWav] wrote (and other plain 16-bit PCM files).
/// Returns null for anything else.
({Float32List samples, int sampleRate})? decodeWav(Uint8List bytes) {
  if (bytes.length < 44) return null;
  final d = ByteData.sublistView(bytes);
  String ascii(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
  if (ascii(0) != 'RIFF' || ascii(8) != 'WAVE') return null;
  var at = 12;
  int? rate, channels, bits;
  while (at + 8 <= bytes.length) {
    final id = ascii(at);
    final size = d.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (id == 'fmt ') {
      if (d.getUint16(body, Endian.little) != 1) return null;
      channels = d.getUint16(body + 2, Endian.little);
      rate = d.getUint32(body + 4, Endian.little);
      bits = d.getUint16(body + 14, Endian.little);
    } else if (id == 'data') {
      if (rate == null || channels == null || bits != 16) return null;
      final frames = (size.clamp(0, bytes.length - body)) ~/ (2 * channels);
      final out = Float32List(frames);
      for (var i = 0; i < frames; i++) {
        var sum = 0.0;
        for (var c = 0; c < channels; c++) {
          sum += d.getInt16(body + (i * channels + c) * 2, Endian.little) / 32768;
        }
        out[i] = sum / channels;
      }
      return (samples: out, sampleRate: rate);
    }
    at = body + size + (size.isOdd ? 1 : 0);
  }
  return null;
}

/// Changes the sample rate, for a microphone and speaker that disagree.
Float32List resample(Float32List input, int from, int to) {
  if (from == to || input.isEmpty) return input;
  final n = (input.length * to / from).round();
  final out = Float32List(n);
  final step = from / to;
  for (var i = 0; i < n; i++) {
    final x = i * step;
    final i0 = x.floor();
    final i1 = i0 + 1 < input.length ? i0 + 1 : i0;
    final f = x - i0;
    out[i] = input[i0] * (1 - f) + input[i1] * f;
  }
  return out;
}

/// The loudest sample in each of [count] slices, for drawing a waveform.
List<double> peaksOf(Float32List samples, int count) {
  if (samples.isEmpty) return List.filled(count, 0);
  final out = <double>[];
  final per = samples.length / count;
  for (var k = 0; k < count; k++) {
    final a = (k * per).floor(), b = ((k + 1) * per).ceil().clamp(a + 1, samples.length);
    var m = 0.0;
    for (var i = a; i < b; i++) {
      final v = samples[i].abs();
      if (v > m) m = v;
    }
    out.add(m);
  }
  return out;
}
