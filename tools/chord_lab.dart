// Chord-lab: the corpus plus the bundled demo recording, chord by chord, so a change to the
// templates can be judged against the real thing and not only against synthetic signals.
// Run with:  dart run tools/chord_lab.dart
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';

String _root(String c) => RegExp(r'^[A-G][#b]?').firstMatch(c)?.group(0) ?? c;

void main(List<String> args) {
  final dir = Directory('flutter_app/test/corpus');
  final truth =
      jsonDecode(File('${dir.path}/ground_truth.json').readAsStringSync()) as Map<String, dynamic>;
  final cases = (truth['cases'] as List).cast<Map<String, dynamic>>();

  var rootHits = 0, exact = 0, total = 0;
  for (final c in cases) {
    final file = File('${dir.path}/${c['file']}');
    if (!file.existsSync()) continue;
    final pcm = decodeWav(file.readAsBytesSync());
    if (pcm == null) continue;
    final r = Analyzer().analyse(pcm);
    final bars = (c['bars'] as List).cast<Map<String, dynamic>>();
    var rh = 0, ex = 0;
    for (final tb in bars) {
      final mid = ((tb['start'] as num).toDouble() + (tb['end'] as num).toDouble()) / 2;
      final m = r.bars.where((b) => mid >= b.start && mid < b.end).toList();
      if (m.isEmpty) continue;
      if (_root(m.first.chord) == _root(tb['chord'] as String)) rh++;
      if (m.first.chord == tb['chord']) ex++;
    }
    rootHits += rh;
    exact += ex;
    total += bars.length;
    stdout.writeln('${(c['file'] as String).padRight(20)} root ${rh}/${bars.length} exact ${ex}/${bars.length}');
  }
  if (total > 0) {
    stdout.writeln('corpus: root ${(100 * rootHits / total).toStringAsFixed(1)}% '
        'exact ${(100 * exact / total).toStringAsFixed(1)}%');
  }

  // the demo: C G Am F at 90.5 BPM
  final demo = File('flutter_app/assets/demo/demo.wav');
  if (!demo.existsSync()) return;
  final pcm = decodeWav(demo.readAsBytesSync());
  if (pcm == null) return;
  final r = Analyzer().analyse(pcm);
  stdout.writeln('\ndemo: ${r.bpm.toStringAsFixed(1)} BPM, ${r.keyName}, ${r.bars.length} bars');
  final expect = ['C', 'G', 'Am', 'F'];
  // what the chroma says in each bar: the five loudest bins, so a wrong chord can be traced to the
  // spectrum it was decided from instead of guessed at
  final chroma = Analyzer().chromaFrames(pcm);
  const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  for (final b in r.bars) {
    final a = (b.start * 22050 / 512).round();
    final z = (b.end * 22050 / 512).round();
    final acc = List<double>.filled(12, 0);
    var n = 0;
    for (var f = a; f < z && f < chroma.length; f++) {
      for (var k = 0; k < 12; k++) {
        acc[k] += chroma[f][k];
      }
      n++;
    }
    if (n == 0) continue;
    for (var k = 0; k < 12; k++) {
      acc[k] /= n;
    }
    final order = List<int>.generate(12, (i) => i)..sort((x, y) => acc[y].compareTo(acc[x]));
    stdout.writeln('   chroma: ${order.take(5).map((k) => '${names[k]} ${acc[k].toStringAsFixed(2)}').join('  ')}');
  }
  for (final b in r.bars) {
    final want = expect[(b.index - 1) % 4];
    final ok = _root(b.chord) == _root(want) ? 'ok ' : 'MISS';
    stdout.writeln('bar ${b.index.toString().padLeft(2)} '
        '${b.start.toStringAsFixed(2)}-${b.end.toStringAsFixed(2)}  '
        '${b.chord.padRight(7)} want ${want.padRight(4)} $ok  conf ${b.confidence.toStringAsFixed(2)}');
  }
  final hits = r.bars.where((b) => _root(b.chord) == _root(expect[(b.index - 1) % 4])).length;
  stdout.writeln('demo root hits: $hits/${r.bars.length}');
}
