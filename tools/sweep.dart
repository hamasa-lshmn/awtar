// Sweep the chroma/scoring knobs over the corpus and the demo, so a change is chosen by evidence.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../flutter_app/lib/analysis/pipeline.dart';

String _root(String c) => RegExp(r'^[A-G][#b]?').firstMatch(c)?.group(0) ?? c;

void main() {
  final dir = Directory('flutter_app/test/corpus');
  final truth =
      jsonDecode(File('${dir.path}/ground_truth.json').readAsStringSync()) as Map<String, dynamic>;
  final cases = (truth['cases'] as List).cast<Map<String, dynamic>>();
  final corpus = <String, Float64List>{};
  for (final c in cases) {
    final f = File('${dir.path}/${c['file']}');
    if (!f.existsSync()) continue;
    final pcm = decodeWav(f.readAsBytesSync());
    if (pcm != null) corpus[c['file'] as String] = pcm;
  }
  final demoPcm = decodeWav(File('flutter_app/assets/demo/demo.wav').readAsBytesSync())!;
  const demoTruth = ['C', 'G', 'Am', 'F'];

  void run(String label, void Function() set) {
    set();
    Analyzer.resetTuning();
    var rootHits = 0, total = 0, exact = 0;
    for (final c in cases) {
      final pcm = corpus[c['file'] as String];
      if (pcm == null) continue;
      final r = Analyzer().analyse(pcm);
      final bars = (c['bars'] as List).cast<Map<String, dynamic>>();
      for (final tb in bars) {
        final mid = ((tb['start'] as num).toDouble() + (tb['end'] as num).toDouble()) / 2;
        final m = r.bars.where((b) => mid >= b.start && mid < b.end).toList();
        total++;
        if (m.isEmpty) continue;
        if (_root(m.first.chord) == _root(tb['chord'] as String)) rootHits++;
        if (m.first.chord == tb['chord']) exact++;
      }
    }
    final demo = Analyzer().analyse(demoPcm);
    final hits = demo.bars
        .where((b) => _root(b.chord) == _root(demoTruth[(b.index - 1) % 4]))
        .length;
    stdout.writeln('${label.padRight(46)} corpus root ${(100 * rootHits / total).toStringAsFixed(1)}% '
        'exact ${(100 * exact / total).toStringAsFixed(1)}%   demo ${hits}/${demo.bars.length}  '
        '${demo.bars.map((b) => b.chord).join(' ')}');
  }

  for (final fold in [false, true]) {
    for (final seventh in [1.0, 0.85, 0.7]) {
      for (final bass in [0.0, 0.2, 0.45]) {
        run('fold ${fold ? 'new' : 'old'} seventh $seventh bass $bass', () {
          Analyzer.candidateFold = fold;
          Analyzer.seventhWeight = seventh;
          Analyzer.bassBonus = bass;
          Analyzer.harmonicDecay = 0.55;
          Analyzer.maxOverOctaves = true;
        });
      }
    }
  }
}
