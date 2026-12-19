import 'dart:convert';
import 'dart:io';
import '../flutter_app/lib/analysis/pipeline.dart';
void main() {
  final meta = jsonDecode(File('/tmp/rendered/lc6183554.json').readAsStringSync()) as Map<String, dynamic>;
  final pcm = decodeWav(File('/tmp/rendered/lc6183554.wav').readAsBytesSync())!;
  final r = Analyzer().analyse(pcm);
  final bpm = (meta['tempo'] as num).toDouble();
  print('bpm detected ${r.bpm.toStringAsFixed(1)} vs ${bpm.toStringAsFixed(1)}  key ${r.keyName} vs ${(meta['key'] as Map)['label']}');
  final truth = (meta['bars'] as List).cast<Map<String, dynamic>>();
  for (var i = 0; i < truth.length && i < 14; i++) {
    final t = truth[i];
    final start = (t['start'] as num).toDouble() * 60 / bpm;
    final end = (t['end'] as num).toDouble() * 60 / bpm;
    final mid = (start + end) / 2;
    final m = r.bars.where((b) => mid >= b.start && mid < b.end).toList();
    print('bar ${t['bar']} want ${t['chord'].toString().padRight(6)} got ${m.isEmpty ? '-' : m.first.chord}  app bars ${r.bars.length}');
  }
}
