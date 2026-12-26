// The ear training's note, before and after the string model changed, written as two WAV files so
// the difference can be heard rather than described. The old one is the formula the app used
// (a sum of five sines at fixed amplitudes); the new one is the app's own ChordSynth.note().
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:awtar/audio/chord_synth.dart';

const int rate = 22050;

void main() {
  const hz = 440.0;
  const seconds = 1.2;

  // ---- old: five sines, fixed amplitudes, exponential envelope
  final n = (rate * seconds).round();
  final old = Float64List(n);
  for (var k = 0; k < n; k++) {
    final t = k / rate;
    var v = 0.0;
    for (var h = 1; h <= 5; h++) {
      v += math.sin(2 * math.pi * hz * h * t) / (h * h);
    }
    old[k] = v * math.exp(-2.8 * t) * math.min(1.0, t / 0.005) * 0.5;
  }
  File('/downloads/awtar-tone-old.wav').writeAsBytesSync(wav(old));

  // ---- new: the app's own plucked string
  final now = ChordSynth.note(69, duration: seconds); // A4 = 440 Hz
  File('/downloads/awtar-tone-new.wav').writeAsBytesSync(now);
  print('wrote old ${wav(old).length} bytes, new ${now.length} bytes');
}

Uint8List wav(Float64List samples) {
  final data = ByteData(44 + samples.length * 2);
  void str(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    data.setInt16(44 + i * 2, v, Endian.little);
  }
  return data.buffer.asUint8List();
}
