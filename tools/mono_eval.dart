// Tab from audio on monophonic material: pitch, onset within 50 ms, and whether the note lands on
// the string a player would use. Corpus: /tmp/mono_wav, labels exact by construction.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../flutter_app/lib/analysis/pipeline.dart';
import '../flutter_app/lib/audio/melody.dart';
import '../flutter_app/lib/tab/tab.dart' as tablib;

void main(List<String> args) {
  final dir = Directory(args.isEmpty ? '/tmp/mono_wav' : args[0]);
  var files = 0, truth = 0, pitched = 0, onset50 = 0, onset25 = 0, stringOk = 0, stringChecked = 0;
  var uncertain = 0, uncertainHit50 = 0;
  var slotOk = 0, slotNear = 0;
  var extra = 0;
  for (final f in dir.listSync().whereType<File>()) {
    if (!f.path.endsWith('.wav')) continue;
    final spec = jsonDecode(File(f.path.replaceAll('/mono_wav/', '/mono/').replaceAll('.wav', '.json')).readAsStringSync()) as Map<String, dynamic>;
    final tn = [
      for (final n in (spec['notes'] as List)) (start: (n['start'] as num).toDouble(), midi: (n['midi'] as num).toInt())
    ];
    final bpm = ((spec['bpm'] as num?) ?? 120).toDouble();
    final eighth = 30.0 / (bpm <= 0 ? 120 : bpm);
    final pcm = decodeWav(f.readAsBytesSync());
    if (pcm == null) continue;
    final got = transcribeMelody(pcm);
    files++;
    truth += tn.length;
    extra += got.length;
    // one-to-one assignment in time order: sequence alignment, each truth note and each
    // transcribed note used at most once, a pitch match only counts when the times agree
    final n = tn.length, m = got.length;
    final score = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    bool link(int i, int j) =>
        tn[i].midi == got[j].midi && (tn[i].start - got[j].start).abs() <= 0.12;
    for (var i = 1; i <= n; i++) {
      for (var j = 1; j <= m; j++) {
        var best = math.max(score[i - 1][j], score[i][j - 1]);
        if (link(i - 1, j - 1)) {
          final d = score[i - 1][j - 1] + 1;
          if (d > best) best = d;
        }
        score[i][j] = best;
      }
    }
    var pairs = <(int, int)>[];
    var i = n, j = m;
    while (i > 0 && j > 0) {
      if (link(i - 1, j - 1) && score[i][j] == score[i - 1][j - 1] + 1) {
        pairs.add((i - 1, j - 1));
        i--;
        j--;
      } else if (score[i - 1][j] >= score[i][j - 1]) {
        i--;
      } else {
        j--;
      }
    }
    pairs = pairs.reversed.toList();

    final tab = tablib.buildTab(got.map((x) => x.toNote()).toList(), 'guitar', bpm: 120);
    final placed = <(int, int, int)>[];
    for (final cell in tab.grid) {
      if (cell == null) continue;
      for (final x in cell) {
        placed.add((x.midi, x.stringIndex, x.fret));
      }
    }
    for (final pr in pairs) {
      final t = tn[pr.$1];
      final g = got[pr.$2];
      pitched++;
      final d = (g.start - t.start).abs();
      final ds = ((g.start / eighth).round() - (t.start / eighth).round()).abs();
      if (ds == 0) {
        slotOk++;
        slotNear++;
      } else if (ds == 1) {
        slotNear++;
      }
      if (!g.onsetCertain) {
        uncertain++;
        if (d <= 0.05) uncertainHit50++;
      }
      if (d <= 0.05) onset50++;
      if (d <= 0.025) onset25++;
      final ref = _firstPosition(t.midi);
      if (ref == null) continue;
      stringChecked++;
      for (final x in placed) {
        if (x.$1 == t.midi) {
          if (x.$2 == 5 - ref.$1) stringOk++;
          break;
        }
      }
    }
  }
  String pct(int a, int b) => b == 0 ? '0' : (100 * a / b).toStringAsFixed(1);
  stdout.writeln('lines $files, truth notes $truth, transcribed $extra');
  stdout.writeln('pitch recall: $pitched of $truth (${pct(pitched, truth)}%)');
  stdout.writeln('pitch precision: $pitched of $extra transcribed (${pct(pitched, extra)}%)');
  stdout.writeln('onset within 50 ms: $onset50 of $pitched (${pct(onset50, pitched)}%)');
  stdout.writeln('no attack near the note: $uncertain of $pitched, of which within 50 ms '
      '$uncertainHit50 (${pct(uncertainHit50, uncertain)}%)');
  stdout.writeln('onset within 25 ms: $onset25 of $pitched (${pct(onset25, pitched)}%)');
  stdout.writeln('eighth-note slot: $slotOk of $pitched (${pct(slotOk, pitched)}%), within one slot $slotNear (${pct(slotNear, pitched)}%)');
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
