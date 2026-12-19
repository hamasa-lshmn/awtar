import 'dart:io';
import 'package:awtar/audio/melody.dart';
import 'package:awtar/analysis/pipeline.dart';

void main(List<String> args) {
  for (final path in args) {
    final pcm = decodeWav(File(path).readAsBytesSync());
    if (pcm == null) continue;
    final notes = transcribeMelody(pcm);
    final uncertain = notes.where((n) => !n.onsetCertain).length;
    stdout.writeln('${path.split('/').last}: ${notes.length} notes, $uncertain uncertain');
  }
}
