// The tempo candidates for each Lieder piece, with the signals that could tell a real bar from half
// of one. Prints one JSON line per piece so the rule can be chosen from measurements, not guesses.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';
import 'real_corpus.dart' show decodeWav;

void main(List<String> args) {
  final dir = Directory(args.isNotEmpty ? args.first : '/tmp/rendered');
  final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    if (f.path.endsWith('manifest.json')) continue;
    final meta = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    final id = meta['id'] as String;
    final wav = File('${dir.path}/$id.wav');
    if (!wav.existsSync()) continue;
    final pcm = decodeWav(wav.readAsBytesSync());
    if (pcm == null) continue;
    final ref = (meta['tempo'] as num).toDouble();
    List<GridSignal> signals;
    double chosen;
    try {
      signals = Analyzer().gridSignals(pcm);
      chosen = Analyzer().analyse(pcm).bpm;
    } catch (e, st) {
      stderr.writeln('FAILED $id: $e');
      stderr.writeln(st.toString().split('\n').take(8).join('\n'));
      continue;
    }
    stdout.writeln(jsonEncode({
      'id': id,
      'ref': ref,
      'chosen': chosen,
      'signals': [for (final s in signals) s.toJson()],
    }));
  }
}
