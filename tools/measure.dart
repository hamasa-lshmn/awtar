// Local measurement harness: runs the Dart pipeline over the corpus and prints the table.
// Run with:  dart run tools/measure.dart [--beats]
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../flutter_app/lib/analysis/pipeline.dart';

void main(List<String> args) {
  final showBeats = args.contains('--beats');
  final dir = Directory('flutter_app/test/corpus');
  final truth = jsonDecode(File('${dir.path}/ground_truth.json').readAsStringSync()) as Map<String, dynamic>;
  final cases = (truth['cases'] as List).cast<Map<String, dynamic>>();

  var sumRoot = 0.0, sumQ = 0.0, sumExact = 0.0, sumBound = 0.0;
  var n = 0;
  stdout.writeln('CASE                 ROOT   MAJ/MIN  EXACT  BOUNDARY  BARS(det/truth)  BPM(det/truth)  ms');
  for (final c in cases) {
    final file = File('${dir.path}/${c['file']}');
    if (!file.existsSync()) continue;
    final pcm = decodeWav(file.readAsBytesSync());
    if (pcm == null) {
      stdout.writeln('${c['file']}: could not decode');
      continue;
    }
    final sw = Stopwatch()..start();
    final r = Analyzer().analyse(pcm);
    sw.stop();

    final bars = (c['bars'] as List).cast<Map<String, dynamic>>();
    final beatLen = 60.0 / (c['bpm'] as num).toDouble();
    var rootHits = 0, qHits = 0, exactHits = 0, boundHits = 0, compared = 0;

    for (final tb in bars) {
      final tStart = (tb['start'] as num).toDouble();
      final tEnd = (tb['end'] as num).toDouble();
      final mid = (tStart + tEnd) / 2;
      final match = r.bars.where((b) => mid >= b.start && mid < b.end).toList();
      compared++;
      if (match.isEmpty) continue;
      final got = match.first;
      if (_root(got.chord) == _root(tb['chord'] as String)) rootHits++;
      if (_isMinor(got.chord) == _isMinor(tb['chord'] as String)) qHits++;
      if (got.chord == tb['chord']) exactHits++;
      if ((got.start - tStart).abs() <= beatLen / 2) boundHits++;
    }

    final root = compared == 0 ? 0.0 : rootHits / compared;
    final q = compared == 0 ? 0.0 : qHits / compared;
    final ex = compared == 0 ? 0.0 : exactHits / compared;
    final bd = compared == 0 ? 0.0 : boundHits / compared;
    sumRoot += root;
    sumQ += q;
    sumExact += ex;
    sumBound += bd;
    n++;

    final name = (c['file'] as String).replaceAll('.wav', '');
    stdout.writeln('${name.padRight(20)} '
        '${(root * 100).toStringAsFixed(0).padLeft(4)}%  '
        '${(q * 100).toStringAsFixed(0).padLeft(6)}%  '
        '${(ex * 100).toStringAsFixed(0).padLeft(4)}%  '
        '${(bd * 100).toStringAsFixed(0).padLeft(6)}%  '
        '${'${r.bars.length}/${bars.length}'.padLeft(13)}  '
        '${'${r.bpm.toStringAsFixed(0)}/${(c['bpm'] as num).toStringAsFixed(0)}'.padLeft(12)}  '
        '${sw.elapsedMilliseconds}');

    if (showBeats) {
      stdout.writeln('   beats: ${r.beats.length}, first: ${r.beats.take(10).map((b) => b.toStringAsFixed(2)).join(', ')}');
      stdout.writeln('   detected bars: ${r.bars.map((b) => '${b.index}:${b.chord}@${b.start.toStringAsFixed(2)}').take(8).join('  ')}');
      stdout.writeln('   truth bars:    ${bars.map((b) => '${b['chord']}@${(b['start'] as num).toStringAsFixed(2)}').take(8).join('  ')}');
    }
  }
  if (n > 0) {
    stdout.writeln('${'MEAN'.padRight(20)} '
        '${(sumRoot / n * 100).toStringAsFixed(0).padLeft(4)}%  '
        '${(sumQ / n * 100).toStringAsFixed(0).padLeft(6)}%  '
        '${(sumExact / n * 100).toStringAsFixed(0).padLeft(4)}%  '
        '${(sumBound / n * 100).toStringAsFixed(0).padLeft(6)}%');
  }
}

String _root(String chord) {
  final m = RegExp(r'^([A-G][#b]?)').firstMatch(chord);
  return m?.group(1) ?? chord;
}

bool _isMinor(String chord) {
  final q = chord.replaceFirst(RegExp(r'^[A-G][#b]?'), '');
  return q.startsWith('m') && !q.startsWith('maj');
}
