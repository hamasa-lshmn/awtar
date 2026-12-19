// Tab from audio: transcribe the top line of a clip, assign it to strings, and report how much of
// it a guitarist could actually play. Run: dart tools/tab_audio.dart <dir> [dir...]
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';
import '../flutter_app/lib/audio/melody.dart';
import '../flutter_app/lib/tab/tab.dart' as tablib;

void main(List<String> args) {
  final dirs = args.isEmpty ? ['/tmp/guitar'] : args;
  var files = 0, notes = 0, assigned = 0, onChord = 0, checked = 0;
  for (final d in dirs) {
    final dir = Directory(d);
    if (!dir.existsSync()) continue;
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.wav')) continue;
      final pcm = decodeWav(f.readAsBytesSync());
      if (pcm == null) continue;
      final analysis = Analyzer().analyse(pcm);
      final melody = transcribeMelody(pcm);
      if (melody.isEmpty) continue;
      files++;
      final tab = tablib.buildTab(melody.map((n) => n.toNote()).toList(), 'guitar', bpm: analysis.bpm);
      final got = tab.notes.length;
      notes += melody.length;
      assigned += got;
      // is the top-line note a chord tone of the chord the analysis heard there?
      for (final n in melody) {
        final bar = analysis.bars.where((b) => n.start >= b.start && n.start < b.end);
        if (bar.isEmpty) continue;
        checked++;
        final chord = bar.first.chord;
        final root = _pitchClass(chord);
        if (root == null) continue;
        final pc = n.midi % 12;
        if (pc == root || pc == (root + 3) % 12 || pc == (root + 4) % 12 || pc == (root + 7) % 12) onChord++;
      }
      stdout.writeln('${f.path.split('/').last}: ${melody.length} notes -> $got in tab');
    }
  }
  final pct = (a, b) => b == 0 ? '0' : (100 * a / b).toStringAsFixed(1);
  stdout.writeln('files $files, transcribed notes $notes, tabbed $assigned (${pct(assigned, notes)}%), '
      'top-line notes that are chord tones of the analysed chord $onChord of $checked (${pct(onChord, checked)}%)');
}

int? _pitchClass(String chord) {
  const names = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
  if (chord.isEmpty) return null;
  final letter = chord[0].toUpperCase();
  final base = names[letter];
  if (base == null) return null;
  var pc = base;
  if (chord.length > 1 && chord[1] == '#') pc = (pc + 1) % 12;
  if (chord.length > 1 && chord[1] == 'b') pc = (pc + 11) % 12;
  return pc;
}
