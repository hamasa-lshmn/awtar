// Tab from audio on monophonic material: pitch, onset within 50 ms, and whether the note lands on
// the string a player would use. Corpus: /tmp/mono_wav, labels exact by construction.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';
import '../flutter_app/lib/audio/melody.dart';
import '../flutter_app/lib/tab/tab.dart' as tablib;

void main(List<String> args) {
  final dir = Directory(args.isEmpty ? '/tmp/mono_wav' : args[0]);
  var files = 0, truth = 0, pitched = 0, onsetOk = 0, stringOk = 0, stringChecked = 0;
  var extra = 0;
  for (final f in dir.listSync().whereType<File>()) {
    if (!f.path.endsWith('.wav')) continue;
    final spec = jsonDecode(File(f.path.replaceAll('/mono_wav/', '/mono/').replaceAll('.wav', '.json')).readAsStringSync()) as Map<String, dynamic>;
    final tn = [
      for (final n in (spec['notes'] as List)) (start: (n['start'] as num).toDouble(), midi: (n['midi'] as num).toInt())
    ];
    final pcm = decodeWav(f.readAsBytesSync());
    if (pcm == null) continue;
    final got = transcribeMelody(pcm);
    files++;
    truth += tn.length;
    extra += got.length;
    final used = List<bool>.filled(got.length, false);
    final tab = tablib.buildTab(got.map((n) => n.toNote()).toList(), 'guitar', bpm: 120);
    final placed = <(int, int, int)>[];
    for (final cell in tab.grid) {
      if (cell == null) continue;
      for (final n in cell) {
        placed.add((n.midi, n.stringIndex, n.fret));
      }
    }
    for (final t in tn) {
      var best = -1;
      var bestD = 1e9;
      for (var i = 0; i < got.length; i++) {
        if (used[i]) continue;
        final d = (got[i].start - t.start).abs();
        if (d < bestD && d <= 0.12) {
          bestD = d;
          best = i;
        }
      }
      if (best < 0) continue;
      used[best] = true;
      if (got[best].midi != t.midi) continue;
      pitched++;
      if (bestD <= 0.05) onsetOk++;
      // the string a player would use: the lowest-fret position in standard tuning
      final ref = _firstPosition(t.midi);
      if (ref == null) continue;
      stringChecked++;
      for (final p in placed) {
        if (p.$1 == t.midi) {
          if (p.$2 == 5 - ref.$1) stringOk++; // tablib counts strings from the thin e down
          break;
        }
      }
    }
  }
  String pct(int a, int b) => b == 0 ? '0' : (100 * a / b).toStringAsFixed(1);
  stdout.writeln('lines $files, truth notes $truth, transcribed $extra');
  stdout.writeln('pitch: $pitched of $truth correct (${pct(pitched, truth)}%)');
  stdout.writeln('onset within 50 ms: $onsetOk of $pitched (${pct(onsetOk, pitched)}%)');
  stdout.writeln('string a player would use: $stringOk of $stringChecked (${pct(stringOk, stringChecked)}%)');
}

(int, int)? _firstPosition(int midi) {
  const open = [40, 45, 50, 55, 59, 64]; // E A D G B e
  (int, int)? best;
  for (var s = 0; s < open.length; s++) {
    final fret = midi - open[s];
    if (fret < 0 || fret > 15) continue;
    if (best == null || fret < best.$2) best = (s, fret);
  }
  return best;
}
