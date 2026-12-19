// Before and after the octave fold, on the same clip the band screen shows.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/audio/melody.dart';

void main() {
  final raw = jsonDecode(File('flutter_app/assets/demo/demo_melody.json').readAsStringSync()) as Map<String, dynamic>;
  final notes = [
    for (final n in (raw['notes'] as List))
      TranscribedNote(
        start: ((n as Map)['start'] as num).toDouble(),
        dur: (n['dur'] as num).toDouble(),
        midi: (n['midi'] as num).toInt(),
        cents: 0,
      )
  ];
  final folded = foldOctaves(notes);
  var moved = 0;
  var jumpsBefore = 0;
  var jumpsAfter = 0;
  for (var i = 1; i < notes.length; i++) {
    if ((notes[i].midi - notes[i - 1].midi).abs() >= 12) jumpsBefore++;
  }
  for (var i = 0; i < notes.length; i++) {
    if (notes[i].midi != folded[i].midi) moved++;
    if (i > 0 && (folded[i].midi - folded[i - 1].midi).abs() >= 12) jumpsAfter++;
  }
  String line(List<TranscribedNote> ns) => ns
      .take(18)
      .map((n) => '${const ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'][n.midi % 12]}${n.midi ~/ 12 - 1}')
      .join(' ');
  stdout.writeln('before: ${line(notes)}');
  stdout.writeln('after:  ${line(folded)}');
  stdout.writeln('notes ${notes.length}, moved $moved, octave jumps before $jumpsBefore, after $jumpsAfter');
}
