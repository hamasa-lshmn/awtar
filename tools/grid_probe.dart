// Can an onset-based grid score tell the right bar from a subdivision? A diagnostic first.
//
//   dart run tools/grid_probe.dart <audio_dir> <ann_dir> <file...>
//
// For each file the onset envelope is built the way the shipped pipeline builds it (11.025 kHz,
// 1024 window, 256 hop), and a candidate beat period is scored as the mean onset strength at its
// own beat positions divided by the envelope's own mean - so a loud file and a quiet file are
// comparable, and a grid with fewer beats cannot win by having fewer chances. The bar's first beat
// is weighted double. The best phase is searched inside each period.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../flutter_app/lib/analysis/pipeline.dart';

void main(List<String> args) {
  final audioDir = Directory(args[0]);
  final annDir = Directory(args[1]);
  final names = args.sublist(2);

  for (final name in names) {
    final wav = File('${audioDir.path}/${name}_mic.wav');
    final jams = File('${annDir.path}/$name.jams');
    if (!wav.existsSync() || !jams.existsSync()) {
      stdout.writeln('$name: missing');
      continue;
    }
    final raw = jsonDecode(jams.readAsStringSync()) as Map<String, dynamic>;
    final anns = (raw['annotations'] as List).cast<Map<String, dynamic>>();
    final tempoAnn = anns.firstWhere((a) => a['namespace'] == 'tempo', orElse: () => {});
    final trueBpm = ((tempoAnn['data'] as List).first['value'] as num).toDouble();

    final pcm = decodeWav(wav.readAsBytesSync());
    if (pcm == null) continue;
    final half = Float64List((pcm.length + 1) ~/ 2);
    for (var i = 0; i < half.length; i++) {
      final a = 2 * i;
      final b = a + 1;
      half[i] = b < pcm.length ? 0.5 * (pcm[a] + pcm[b]) : pcm[a];
    }
    final onsetAnalyzer = Analyzer(sampleRate: 11025, hop: 256, win: 1024);
    final frames = onsetAnalyzer.spectra(half);
    final env = <double>[];
    for (var i = 1; i < frames.length; i++) {
      var d = 0.0;
      for (var k = 1; k < frames[i].length ~/ 2; k++) {
        final v = frames[i][k] - frames[i - 1][k];
        if (v > 0) d += v;
      }
      env.add(d);
    }
    final rate = onsetAnalyzer.sampleRate / onsetAnalyzer.hop;
    var mean = 0.0;
    for (final e in env) {
      mean += e;
    }
    mean /= env.length;
    if (mean <= 0) continue;

    double scoreAt(double period) {
      // the best phase inside one period, with the bar's first beat counted double
      var best = 0.0;
      final steps = 16;
      for (var s = 0; s < steps; s++) {
        final phase = period * s / steps;
        var sum = 0.0;
        var weight = 0.0;
        var beat = 0;
        for (var t = phase; t < env.length / rate; t += period) {
          final idx = (t * rate).round();
          if (idx < 0 || idx >= env.length) break;
          final w = beat % 4 == 0 ? 2.0 : 1.0;
          sum += env[idx] * w;
          weight += w;
          beat++;
        }
        if (weight == 0) continue;
        final v = (sum / weight) / mean;
        if (v > best) best = v;
      }
      return best;
    }

    final truePeriod = 60.0 / trueBpm;
    final rows = <String>[];
    var bestRatio = 0.0;
    var bestScore = -1.0;
    for (final ratio in [0.5, 2 / 3, 0.75, 1.0, 4 / 3, 1.5, 2.0]) {
      final sc = scoreAt(truePeriod / ratio);
      rows.add('${ratio.toStringAsFixed(2)}x: ${sc.toStringAsFixed(2)}');
      if (sc > bestScore) {
        bestScore = sc;
        bestRatio = ratio;
      }
    }
    // the neighbours rule: the winner has to beat the candidate at two thirds and three halves
    final winner = bestRatio;
    stdout.writeln('$name  (label $trueBpm bpm)  ${rows.join('  ')}');
    stdout.writeln('   best ${winner.toStringAsFixed(2)}x, score ${bestScore.toStringAsFixed(2)}');
  }
}
