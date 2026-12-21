// What the app does with a file that is not a tidy 22-second guitar take: a long file, silence, an
// empty file, a corrupt one, a signal with no guitar, something shorter than a second, and a stereo
// 48 kHz file that has to be resampled first.
//
//   dart run tools/edge_eval.dart <file.wav> [--boxed] [--iso]
//
// The WAV is decoded here the way the phone's decoder hands it over: mono, 22050 Hz (linear
// interpolation for other rates, the same arithmetic as AudioDecoder.kt). The guards and the
// analyser are the app's own code, imported from flutter_app/lib.
//
// --boxed  takes the app's current route through the isolate: a List<double> (one boxed object per
//          sample) copied into the isolate and turned back into a Float64List there.
// --iso    takes the proposed route: TransferableTypedData, moved rather than copied.
//
// Nothing here is a phone measurement. It is this machine, and the numbers say so.
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../flutter_app/lib/analysis/pipeline.dart';

int peakRssKb() => ProcessInfo.currentRss ~/ (1024 * 1024);

/// A 16-bit PCM WAV, mixed to mono and linearly resampled to [rate], the way the phone's decoder
/// hands the samples to the app.
Float32List decodeWav(String path, {int rate = 22050}) {
  final bytes = File(path).readAsBytesSync();
  if (bytes.length < 44) throw const FormatException('too short to be a wav');
  final bd = ByteData.sublistView(bytes);
  var pos = 12;
  int? channels;
  int? srcRate;
  int? bits;
  int? dataStart;
  int? dataLen;
  while (pos + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final size = bd.getUint32(pos + 4, Endian.little);
    if (id == 'fmt ') {
      channels = bd.getUint16(pos + 10, Endian.little);
      srcRate = bd.getUint32(pos + 12, Endian.little);
      bits = bd.getUint16(pos + 22, Endian.little);
    } else if (id == 'data') {
      dataStart = pos + 8;
      dataLen = size;
      break;
    }
    pos += 8 + size + (size.isOdd ? 1 : 0);
  }
  if (dataStart == null || channels == null || srcRate == null || bits == null) {
    throw const FormatException('no fmt/data chunk');
  }
  if (bits != 16) throw FormatException('bits=$bits');
  final frames = (dataLen! ~/ (2 * channels));
  final mono = Float32List(frames);
  for (var i = 0; i < frames; i++) {
    var sum = 0.0;
    for (var c = 0; c < channels; c++) {
      sum += bd.getInt16(dataStart + (i * channels + c) * 2, Endian.little) / 32768.0;
    }
    mono[i] = sum / channels;
  }
  if (srcRate == rate || mono.isEmpty) return mono;
  final ratio = rate / srcRate!;
  final outLen = (mono.length * ratio).round();
  final out = Float32List(outLen);
  for (var i = 0; i < outLen; i++) {
    final src = i / ratio;
    final i0 = src.floor().clamp(0, mono.length - 1);
    final i1 = (i0 + 1).clamp(0, mono.length - 1);
    final frac = src - i0;
    out[i] = mono[i0] * (1 - frac) + mono[i1] * frac;
  }
  return out;
}

/// The guards the analyse screen runs before it trusts the decoder: the same thresholds, so a file
/// that fails here fails there with the same sentence.
String? guard(Float32List samples) {
  if (samples.isEmpty) return 'empty';
  var peak = 0.0;
  for (final v in samples) {
    final a = v.abs();
    if (a > peak) peak = a;
  }
  if (peak < 0.004) return 'silent (peak ${peak.toStringAsFixed(4)})';
  if (samples.length < 22050) {
    return 'shorter than a second (${(samples.length / 22050).toStringAsFixed(2)} s)';
  }
  return null;
}

Future<AnalysisResult> viaBoxed(Float32List pcm) async {
  final boxed = pcm.toList(); // one boxed double per sample, what the screen does today
  final port = ReceivePort();
  await Isolate.spawn((Map<String, dynamic> args) {
    final values = (args['samples'] as List).cast<double>();
    final typed = Float64List(values.length);
    for (var i = 0; i < values.length; i++) {
      typed[i] = values[i];
    }
    (args['send'] as SendPort).send(Analyzer().analyse(typed));
  }, {'samples': boxed, 'send': port.sendPort});
  return await port.first as AnalysisResult;
}

Future<AnalysisResult> viaTransfer(Float32List pcm) async {
  final port = ReceivePort();
  final moved = TransferableTypedData.fromList([pcm]);
  await Isolate.spawn((Map<String, dynamic> args) {
    final bytes = (args['samples'] as TransferableTypedData).materialize().asFloat32List();
    final typed = Float64List(bytes.length);
    for (var i = 0; i < bytes.length; i++) {
      typed[i] = bytes[i];
    }
    (args['send'] as SendPort).send(Analyzer().analyse(typed));
  }, {'samples': moved, 'send': port.sendPort});
  return await port.first as AnalysisResult;
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tools/edge_eval.dart <file.wav> [--boxed] [--iso]');
    exit(2);
  }
  final path = args.first;
  final boxed = args.contains('--boxed');
  final iso = args.contains('--iso');
  final base = peakRssKb();
  Float32List pcm;
  try {
    pcm = decodeWav(path);
  } catch (e) {
    print('$path: decode refused: $e');
    return;
  }
  final afterDecode = peakRssKb();
  final seconds = pcm.length / 22050;
  print('$path: ${seconds.toStringAsFixed(1)} s, ${pcm.length} samples, '
      'rss after decode ${afterDecode} MB (was $base)');
  final problem = guard(pcm);
  if (problem != null) {
    print('  guard says: $problem');
    return;
  }
  final watch = Stopwatch()..start();
  final result = boxed
      ? await viaBoxed(pcm)
      : iso
          ? await viaTransfer(pcm)
          : Analyzer().analyse(Float64List.fromList(pcm));
  watch.stop();
  final peak = peakRssKb();
  print('  analyse ${watch.elapsedMilliseconds} ms, peak rss $peak MB '
      '(${(peak / (seconds / 60)).toStringAsFixed(0)} MB per minute of audio)');
  print('  ${result.bars.length} bars, ${result.bpm.toStringAsFixed(1)} bpm, '
      '${result.keyName}, grid confidence ${result.gridConfidence.toStringAsFixed(2)}');
  final chords = result.bars.take(12).map((b) => b.chord).join(' ');
  print('  first bars: $chords');
}
