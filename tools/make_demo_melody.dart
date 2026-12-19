// The top line of the same clip the demo analysis came from, so the band screen can give the flute
// and the voice a real line instead of a copy of the chord chart.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';
import '../flutter_app/lib/audio/melody.dart';

void main() {
  final f = File('flutter_app/assets/demo/demo.wav');
  final pcm = decodeWav(f.readAsBytesSync());
  if (pcm == null) {
    stderr.writeln('cannot decode demo.wav');
    exit(1);
  }
  final notes = transcribeMelody(pcm);
  File('flutter_app/assets/demo/demo_melody.json').writeAsStringSync(jsonEncode({
    'source': 'assets/demo/demo.wav',
    'notes': [
      for (final n in notes) {'start': n.start, 'dur': n.dur, 'midi': n.midi}
    ],
  }));
  stdout.writeln('notes ${notes.length}');
}
