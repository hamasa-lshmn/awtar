import 'dart:io';
import 'package:awtar/analysis/pipeline.dart';
import 'package:awtar/audio/melody.dart';

void main(List<String> args) {
  for (final path in args) {
    final pcm = decodeWav(File(path).readAsBytesSync());
    if (pcm == null) continue;
    final r = Analyzer().analyse(pcm);
    final notes = transcribeMelody(pcm);
    final uncertain = notes.where((n) => !n.onsetCertain).length;
    if (r.bars.isEmpty) continue;
    stdout.writeln('${path.split('/').last} firstBar ${r.bars.first.start.toStringAsFixed(2)} '
        'bars ${r.bars.length} notes ${notes.length} uncertain $uncertain');
  }
}
