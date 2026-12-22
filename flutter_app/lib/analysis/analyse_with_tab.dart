import 'dart:typed_data';

import '../audio/melody.dart';
import '../tab/tab.dart' as tablib;
import 'pipeline.dart';

/// The analysis, and the tab read off the same samples.
///
/// One function, so the phone's analyse flow and the screenshot start run the same code: the
/// isolate in the analyse screen calls this, and nothing about the tab is rebuilt anywhere else.
/// The tab is only read when the analysis already hears one line, because on a strummed file the
/// transcription costs as much as the analysis and the panel could not show the result.
({AnalysisResult result, Map<String, dynamic>? tab}) analyseWithTab(Float64List pcm) {
  final result = Analyzer().analyse(pcm);
  Map<String, dynamic>? tabJson;
  if (result.monophony >= 0.35) {
    try {
      final melody = transcribeMelody(pcm);
      final tab = tablib.buildTab(melody.map((n) => n.toNote()).toList(), 'guitar',
          bpm: result.bpm);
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
            'onsetCertain': !uncertainStarts
                .any((t) => (t - start).abs() < (tab.beat / tab.subdivision) * 0.5),
          });
        }
      }
      tabJson = {
        'bpm': result.bpm,
        'tuning': 'guitar',
        'tempoUncertain': result.gridConfidence < 0.35,
        'monophony': result.monophony,
        'singleLine': true,
        'notes': notes,
      };
    } catch (_) {
      tabJson = null;
    }
  }
  return (result: result, tab: tabJson);
}
