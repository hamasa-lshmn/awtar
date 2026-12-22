// Pick a real single line for the tab demo: transcribe a take and report how monophonic it is.
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart' show decodeWav;
import '../flutter_app/lib/audio/melody.dart';

void main(List<String> args) {
  for (final path in args) {
    final pcm = decodeWav(File(path).readAsBytesSync());
    if (pcm == null) {
      stdout.writeln('$path: cannot decode');
      continue;
    }
    final m = transcribeMelody(pcm);
    final frets = m.map((n) => n.toNote().midi).toList();
    stdout.writeln('$path\t${m.length} notes\t${frets.join(',')}');
  }
}
