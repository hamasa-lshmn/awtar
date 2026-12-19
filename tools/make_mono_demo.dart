// Build the monophonic demo the tab panel is shown on: a real single line rendered as guitar, run
// through the real pipeline and the real transcriber, then written as assets. Nothing here is
// hand-written: the chords and the fret numbers are what the code produces.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';
import '../flutter_app/lib/audio/melody.dart';
import '../flutter_app/lib/tab/tab.dart' as tablib;

void main(List<String> args) {
  final wav = args.isEmpty ? '/tmp/mono_wav/lc30065840_0.wav' : args[0];
  final pcm = decodeWav(File(wav).readAsBytesSync());
  if (pcm == null) {
    stderr.writeln('cannot decode $wav');
    exit(1);
  }
  final result = Analyzer().analyse(pcm);
  final melody = transcribeMelody(pcm);
  final tab = tablib.buildTab(melody.map((n) => n.toNote()).toList(), 'guitar', bpm: result.bpm);

  // the same shape toSongAnalysis() writes, built here so the script stays free of Flutter
  final analysis = {
    'id': 'mono-demo',
    'title': 'خط واحد',
    'duration': result.duration,
    'bpm': result.bpm,
    'tempoStable': true,
    'tempoConfidence': 0.7,
    'beats': result.beats,
    'bars': [
      for (final b in result.bars)
        {
          'index': b.index,
          'start': b.start,
          'end': b.end,
          'chord': b.chord,
          'confidence': b.confidence,
          'chords': [
            for (final c in b.segments)
              {'start': c.start, 'end': c.end, 'chord': c.chord, 'confidence': c.confidence}
          ],
        }
    ],
    'key': {'name': result.keyName, 'confidence': 'medium'},
    'sections': [
      for (final s in result.sections) {'label': s.label, 'start': s.start, 'end': s.end}
    ],
    'maqam': const [],
    'note': 'خط واحد من العزف',
  };

  // does the analysis itself hear one line? A single voice puts most of the chroma in one pitch
  // class; a strummed chord spreads it over three or four. That judgement is what decides whether
  // the tab panel is offered at all.
  final chroma = Analyzer().chromaFrames(pcm);
  var dominated = 0;
  for (final f in chroma) {
    var total = 0.0;
    var top = 0.0;
    for (final v in f) {
      total += v;
      if (v > top) top = v;
    }
    if (total > 1e-9 && top / total > 0.42) dominated++;
  }
  final monophony = chroma.isEmpty ? 0.0 : dominated / chroma.length;

  // where the transcription heard no attack, the note still exists but its start is a guess
  final uncertainStarts = [
    for (final n in melody)
      if (!n.onsetCertain) n.start
  ];
  final notes = <Map<String, dynamic>>[];
  for (var col = 0; col < tab.grid.length; col++) {
    final cell = tab.grid[col];
    if (cell == null) continue;
    for (final n in cell) {
      final start = tab.beat * col / tab.subdivision * 1.0;
      notes.add({
        'start': start,
        'string': n.stringIndex,
        'fret': n.fret,
        'midi': n.midi,
        // the grid cell is the note's start quantised to the beat, so the note can sit up to half a
        // slot away from the cell it was placed in
        'onsetCertain': !uncertainStarts
            .any((t) => (t - start).abs() < (tab.beat / tab.subdivision) * 0.5),
      });
    }
  }
  final tabJson = {
    'bpm': result.bpm,
    'tuning': 'guitar',
    'tempoUncertain': false,
    'monophony': monophony,
    'singleLine': monophony >= 0.35,
    'notes': notes,
  };

  File('flutter_app/assets/demo/mono_analysis.json').writeAsStringSync(jsonEncode(analysis));
  File('flutter_app/assets/demo/mono_tab.json').writeAsStringSync(jsonEncode(tabJson));
  stdout.writeln('bpm ${result.bpm.toStringAsFixed(1)}, bars ${result.bars.length}, '
      'notes ${melody.length} -> ${notes.length} in tab, monophony ${(100 * monophony).toStringAsFixed(1)}%');
}
