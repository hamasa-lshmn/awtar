// What kind of bar the chord stage gets wrong on the Lieder corpus.
//
// The headline number (root 54.4%, exact 31.7% over 1,659 bars) says the stage is weak on real
// piano music; it does not say where. This counts the misses by the character of the chord that was
// actually there, so the next model change has a target instead of a hope.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';
import 'real_corpus.dart' show pcOf, rootOf, qualityOf, decodeWav;

void main(List<String> args) {
  final dir = Directory(args.isNotEmpty ? args.first : '/tmp/rendered');
  final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  const classes = [
    'plain triad',
    'inversion (slash bass)',
    'seventh chord',
    'chromatic (root outside the key)',
    'seventh inside a chromatic root',
  ];
  final barsIn = {for (final c in classes) c: 0};
  final missesIn = {for (final c in classes) c: 0};
  final exactIn = {for (final c in classes) c: 0};

  var total = 0, exactTotal = 0, rootTotal = 0;
  final examples = <String, List<String>>{};

  for (final f in files) {
    if (f.path.endsWith('manifest.json')) continue;
    final meta = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    final id = meta['id'] as String;
    final wav = File('${dir.path}/$id.wav');
    if (!wav.existsSync()) continue;
    final pcm = decodeWav(wav.readAsBytesSync());
    if (pcm == null) continue;
    final result = Analyzer().analyse(pcm);
    final bpm = (meta['tempo'] as num).toDouble();
    final keyLabel = (meta['key'] as Map)['label'] as String;
    final keyPcs = _keyPitchClasses(keyLabel);
    final truth = (meta['bars'] as List).cast<Map<String, dynamic>>();

    for (final t in truth) {
      final start = (t['start'] as num).toDouble() * 60.0 / bpm;
      final end = (t['end'] as num).toDouble() * 60.0 / bpm;
      final mid = (start + end) / 2;
      final want = t['chord'] as String;
      BarSegment? got;
      for (final bar in result.bars) {
        for (final seg in bar.segments) {
          if (mid >= seg.start && mid < seg.end) got = seg;
        }
      }
      final wantRoot = pcOf(rootOf(want));
      final seventh = qualityOf(want).contains('7');
      final chromatic = !keyPcs.contains(wantRoot);
      final slash = want.contains('/');
      final kind = slash
          ? 'inversion (slash bass)'
          : seventh && chromatic
              ? 'seventh inside a chromatic root'
              : seventh
                  ? 'seventh chord'
                  : chromatic
                      ? 'chromatic (root outside the key)'
                      : 'plain triad';

      total++;
      barsIn[kind] = barsIn[kind]! + 1;
      if (got == null) {
        missesIn[kind] = missesIn[kind]! + 1;
        continue;
      }
      final ok = got.chord == want;
      final rootOk = pcOf(rootOf(got.chord)) == wantRoot;
      if (rootOk) rootTotal++;
      if (ok) {
        exactTotal++;
        exactIn[kind] = exactIn[kind]! + 1;
      } else {
        missesIn[kind] = missesIn[kind]! + 1;
        final list = examples.putIfAbsent(kind, () => <String>[]);
        if (list.length < 6) list.add('$id: $want → ${got.chord}');
      }
    }
  }

  stdout.writeln('Lieder corpus: $total bars, exact ${_pct(exactTotal, total)}%, '
      'root ${_pct(rootTotal, total)}%');
  stdout.writeln('');
  stdout.writeln('CLASS                              BARS   SHARE   MISSED  MISS RATE  OF ALL MISSES');
  for (final kind in classes) {
    final n = barsIn[kind]!;
    final m = missesIn[kind]!;
    final ofMisses = _pct(m, total - exactTotal);
    stdout.writeln('${kind.padRight(32)} ${n.toString().padLeft(6)} '
        '${_pct(n, total).toString().padLeft(6)}% ${m.toString().padLeft(8)} '
        '${_pct(m, n).toString().padLeft(9)}% ${ofMisses.toString().padLeft(12)}%');
  }
  stdout.writeln('');
  for (final kind in classes) {
    final list = examples[kind];
    if (list == null) continue;
    stdout.writeln('$kind:');
    for (final e in list) {
      stdout.writeln('  $e');
    }
  }
}

String _pct(int a, int b) => b == 0 ? '0.0' : (100 * a / b).toStringAsFixed(1);

List<int> _keyPitchClasses(String label) {
  const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  final parts = label.trim().split(RegExp(r'\s+'));
  const flats = {'Db': 1, 'Eb': 3, 'Gb': 6, 'Ab': 8, 'Bb': 10};
  var root = names.indexOf(parts.first);
  if (root < 0) root = flats[parts.first] ?? 0;
  final minor = label.toLowerCase().contains('min');
  const major = [0, 2, 4, 5, 7, 9, 11];
  const harm = [0, 2, 3, 5, 7, 8, 11];
  final steps = minor ? harm : major;
  return [for (final s in steps) (root + s) % 12];
}
