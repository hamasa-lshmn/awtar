// Where does the beat period come from, and why is it wrong on half of GuitarSet?
//
//   dart run tools/tempo_probe.dart <audio_dir> <ann_dir> [holdout]
//
// For every accompaniment take this computes an onset envelope, its autocorrelation over the same
// lag range the pipeline uses, and asks: is the annotated tempo's lag a peak at all, what rank does
// it hold with and without the 110 BPM prior, and is the pipeline's own answer within 4% of it.
// Nothing is changed here; this is the diagnosis the fix has to follow.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../flutter_app/lib/analysis/pipeline.dart';

void main(List<String> args) {
  final audioDir = Directory(args.isNotEmpty ? args[0] : '/tmp/gs/audio');
  final annDir = Directory(args.length > 1 ? args[1] : '/tmp/gs/ann');
  final holdout = args.length > 2 ? args[2] : '05';

  final files = audioDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('_comp_mic.wav'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  const minBpm = 40.0, maxBpm = 220.0;
  var n = 0;
  var trueIsPeak = 0, trueTopNoPrior = 0, trueTop5NoPrior = 0, trueTopPrior = 0, chosenRight = 0;
  final rows = <String>[];

  for (final f in files) {
    final base = f.uri.pathSegments.last.replaceAll('_mic.wav', '');
    final jams = File('${annDir.path}/$base.jams');
    if (!jams.existsSync()) continue;
    final raw = jsonDecode(jams.readAsStringSync()) as Map<String, dynamic>;
    final anns = (raw['annotations'] as List).cast<Map<String, dynamic>>();
    final tempoAnn = anns.firstWhere((a) => a['namespace'] == 'tempo', orElse: () => {});
    if (tempoAnn.isEmpty) continue;
    final trueBpm = ((tempoAnn['data'] as List).first['value'] as num).toDouble();

    final pcm = decodeWav(f.readAsBytesSync());
    if (pcm == null) continue;
    final analyzer = Analyzer();
    final spectra = analyzer.spectra(pcm);
    final frameRate = analyzer.sampleRate / analyzer.hop;

    // onset envelope: positive change of the summed magnitude spectrum, as a plain proxy for the
    // pipeline's own onset function
    final onsets = Float64List(spectra.length);
    for (var i = 1; i < spectra.length; i++) {
      var d = 0.0;
      for (var k = 1; k < spectra[i].length ~/ 2; k++) {
        final v = spectra[i][k] - spectra[i - 1][k];
        if (v > 0) d += v;
      }
      onsets[i] = d;
    }
    final minLag = (frameRate * 60 / maxBpm).floor();
    final maxLag = (frameRate * 60 / minBpm).ceil();
    final score = <int, double>{};
    final priorScore = <int, double>{};
    for (var lag = minLag; lag <= maxLag; lag++) {
      var sum = 0.0;
      for (var i = 0; i + lag < onsets.length; i++) {
        sum += onsets[i] * onsets[i + lag];
      }
      final bpm = 60 * frameRate / lag;
      final prior = math.exp(-0.5 * math.pow(math.log(bpm / 110.0) / 0.6, 2).toDouble());
      score[lag] = sum;
      priorScore[lag] = sum * prior;
    }
    final trueLag = 60 * frameRate / trueBpm;
    int nearest(double lag) {
      var best = minLag;
      var bestD = 1e9;
      for (final l in score.keys) {
        final d = (l - lag).abs();
        if (d < bestD) {
          bestD = d;
          best = l;
        }
      }
      return best;
    }

    final tLag = nearest(trueLag);
    // is it a local maximum?
    var peak = true;
    for (var d = -2; d <= 2; d++) {
      if (d == 0) continue;
      final l = tLag + d;
      if (score.containsKey(l) && score[l]! > score[tLag]!) peak = false;
    }
    if (peak) trueIsPeak++;

    int rankOf(Map<int, double> m) {
      final mine = m[tLag]!;
      var better = 0;
      for (final e in m.entries) {
        if (e.value > mine) better++;
      }
      return better + 1;
    }

    final rankNoPrior = rankOf(score);
    final rankPrior = rankOf(priorScore);
    if (rankNoPrior == 1) trueTopNoPrior++;
    if (rankNoPrior <= 5) trueTop5NoPrior++;
    if (rankPrior == 1) trueTopPrior++;

    final r = analyzer.analyse(pcm);
    final ratio = r.bpm / trueBpm;
    final right = (ratio - 1).abs() < 0.04;
    if (right) chosenRight++;
    n++;
    rows.add([base, trueBpm.toStringAsFixed(1), r.bpm.toStringAsFixed(1), ratio.toStringAsFixed(2),
        peak ? 'peak' : 'notpeak', rankNoPrior.toString(), rankPrior.toString(),
        base.startsWith(holdout) ? 'holdout' : 'dev'].join(','));
  }

  File('/tmp/tempo_rows.csv').writeAsStringSync(
      'file,ann_bpm,app_bpm,ratio,true_lag,rank_no_prior,rank_with_prior,set\n${rows.join('\n')}\n');
  String pct(int a, int b) => b == 0 ? '-' : '${(100 * a / b).toStringAsFixed(1)}%';
  stdout.writeln('GuitarSet accompaniment takes, $n files. Onset envelope and autocorrelation '
      'rebuilt here; the pipeline is asked only for its own answer.');
  stdout.writeln('the annotated tempo lag is a local peak:        ${pct(trueIsPeak, n)}');
  stdout.writeln('the annotated tempo lag is the top peak, no prior: ${pct(trueTopNoPrior, n)}');
  stdout.writeln('the annotated tempo lag is in the top five, no prior: ${pct(trueTop5NoPrior, n)}');
  stdout.writeln('the annotated tempo lag is the top peak, with the 110 prior: ${pct(trueTopPrior, n)}');
  stdout.writeln('the pipeline answer is within 4%:               ${pct(chosenRight, n)}');
  stdout.writeln('rows: /tmp/tempo_rows.csv');
}
