// Monophonic ground-truth lines: the top voice of a single-voice MusicXML score, made strictly
// monophonic and cut into short lines. Labels are exact by construction.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/tab/score_parser.dart';
import '../flutter_app/lib/tab/tab.dart' show Note;

void main(List<String> args) {
  final dir = Directory(args.isEmpty ? 'flutter_app/test/real_corpus/scores' : args[0]);
  final out = Directory('/tmp/mono');
  out.createSync(recursive: true);
  var lines = 0;
  for (final f in dir.listSync().whereType<File>()) {
    if (!f.path.endsWith('.musicxml') && !f.path.endsWith('.xml')) continue;
    final id = f.path.split('/').last.split('.').first;
    late final ParsedScore score;
    try {
      score = parseMusicXml(f.readAsStringSync());
    } catch (e) {
      stderr.writeln('skip $id: $e');
      continue;
    }
    final sorted = [...score.notes]..sort((a, b) => a.start != b.start ? a.start.compareTo(b.start) : b.midi.compareTo(a.midi));
    final mono = <Note>[];
    for (final n in sorted) {
      if (mono.isNotEmpty) {
        final last = mono.last;
        if (n.start < last.start + last.dur - 0.001) continue;
      }
      mono.add(n);
    }
    if (mono.length < 12) continue;
    var cur = <Note>[];
    var idx = 0;
    void flush() {
      if (cur.length < 8) {
        cur = [];
        return;
      }
      final start = cur.first.start;
      final notes = [
        for (final n in cur) {'start': n.start - start, 'dur': n.dur, 'midi': n.midi}
      ];
      File('${out.path}/${id}_$idx.json').writeAsStringSync(jsonEncode({
        'id': '${id}_$idx',
        'source': f.path,
        'bpm': score.bpm,
        'notes': notes,
      }));
      lines++;
      idx++;
      cur = [];
    }

    for (final n in mono) {
      if (cur.isNotEmpty && (n.start - (cur.last.start + cur.last.dur) > 0.8 || cur.length >= 16)) flush();
      cur.add(n);
    }
    flush();
  }
  stdout.writeln('lines: $lines');
}
