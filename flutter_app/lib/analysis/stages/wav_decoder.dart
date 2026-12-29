import 'dart:math' as math;
import 'dart:typed_data';

/// Minimal WAV reader: 16-bit PCM, any sample rate, mono or stereo, downmixed to mono.
Float64List? decodeWav(Uint8List bytes, {int targetRate = 22050}) {
  if (bytes.length < 44 || targetRate <= 0) return null;
  final bd = ByteData.sublistView(bytes);
  if (String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
    return null;
  }
  var pos = 12;
  int? audioFormat;
  int? channels;
  int? rate;
  int? bits;
  int? dataStart;
  int? dataLen;
  while (pos + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final size = bd.getUint32(pos + 4, Endian.little);
    if (id == 'fmt ') {
      if (size < 16 || pos + 24 > bytes.length) return null;
      audioFormat = bd.getUint16(pos + 8, Endian.little);
      channels = bd.getUint16(pos + 10, Endian.little);
      rate = bd.getUint32(pos + 12, Endian.little);
      bits = bd.getUint16(pos + 22, Endian.little);
    } else if (id == 'data') {
      dataStart = pos + 8;
      if (dataStart > bytes.length) return null;
      dataLen = math.min(size, bytes.length - dataStart);
      break;
    }
    final nextPos = pos + 8 + size + (size.isOdd ? 1 : 0);
    if (nextPos <= pos) break;
    pos = nextPos;
  }
  if (audioFormat != 1 ||
      channels == null ||
      channels <= 0 ||
      rate == null ||
      rate <= 0 ||
      bits != 16 ||
      dataStart == null ||
      dataLen == null) {
    return null;
  }
  final frames = dataLen ~/ (2 * channels);
  if (frames <= 0) return Float64List(0);
  final mono = Float64List(frames);
  for (var i = 0; i < frames; i++) {
    var sum = 0.0;
    for (var c = 0; c < channels; c++) {
      sum += bd.getInt16(dataStart + (i * channels + c) * 2, Endian.little) /
          32768.0;
    }
    mono[i] = sum / channels;
  }
  if (rate == targetRate) return mono;
  // linear resample to the pipeline rate
  final ratio = targetRate / rate;
  final outLen = (frames * ratio).floor();
  if (outLen <= 0) return Float64List(0);
  final out = Float64List(outLen);
  for (var i = 0; i < outLen; i++) {
    final src = i / ratio;
    final i0 = src.floor().clamp(0, frames - 1);
    final i1 = math.min(i0 + 1, frames - 1);
    final frac = src - i0;
    out[i] = mono[i0] * (1 - frac) + mono[i1] * frac;
  }
  return out;
}
