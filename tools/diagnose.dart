// Diagnostic: what do the Am bars and the Fmaj7 bars actually look like in the chroma?
// Run with: dart run tools/diagnose.dart
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';

const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

void main() {
  final dir = Directory('flutter_app/test/corpus');
  final truth = jsonDecode(File('${dir.path}/ground_truth.json').readAsStringSync()) as Map<String, dynamic>;
  final cases = (truth['cases'] as List).cast<Map<String, dynamic>>();

  for (final wanted in ['clean_acoustic.wav', 'slow_harmony.wav']) {
    final c = cases.firstWhere((e) => e['file'] == wanted);
    final pcm = decodeWav(File('${dir.path}/$wanted').readAsBytesSync())!;
    final analyser = Analyzer();
    final frames = analyser.chromaFrames(pcm);
    final frameRate = 22050 / 512;

    stdout.writeln('\n=== $wanted ===');
    for (final bar in (c['bars'] as List).cast<Map<String, dynamic>>()) {
      final chord = bar['chord'] as String;
      if (chord != 'Am' && chord != 'F' && chord != 'C' && chord != 'G') continue;
      final start = (bar['start'] as num).toDouble();
      final end = (bar['end'] as num).toDouble();
      final a = (start * frameRate).round();
      final b = (end * frameRate).round();
      final acc = List<double>.filled(12, 0);
      var n = 0;
      for (var f = a; f < b && f < frames.length; f++) {
        for (var k = 0; k < 12; k++) {
          acc[k] += frames[f][k];
        }
        n++;
      }
      for (var k = 0; k < 12; k++) {
        acc[k] /= n == 0 ? 1 : n;
      }
      final ranked = List.generate(12, (i) => MapEntry(names[i], acc[i]))..sort((x, y) => y.value.compareTo(x.value));
      stdout.writeln('${chord.padRight(5)} @${start.toStringAsFixed(2)}  '
          '${ranked.take(6).map((e) => '${e.key}:${e.value.toStringAsFixed(2)}').join('  ')}');
    }
  }
}
