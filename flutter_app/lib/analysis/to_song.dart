import 'dart:math' as math;

import '../models/envelope.dart';
import '../models/song_analysis.dart';
import 'pipeline.dart';

/// Turn a pipeline result into the model the sheet already draws, so an analysed file plays on the
/// same screen as the demo — same bars, same confidence bands, same motion, driven by the file's
/// own loudness instead of a timer.
SongAnalysis toSongAnalysis(AnalysisResult r, {required String title}) {
  return SongAnalysis(
    id: 'analysed',
    title: title,
    duration: r.duration,
    bpm: r.bpm,
    tempoStable: true,
    tempoConfidence: r.gridConfidence,
    beats: r.beats,
    bars: [
      for (final b in r.bars)
        Bar(
          index: b.index,
          start: b.start,
          end: b.end,
          chord: b.chord,
          confidence: b.confidence,
          chords: [
            for (final s in b.segments)
              BarChord(start: s.start, end: s.end, chord: s.chord, confidence: s.confidence),
          ],
        ),
    ],
    key: r.keyName,
    keyConfidence: 'medium',
    sections: [for (final s in r.sections) Section(label: s.label, start: s.start, end: s.end)],
    maqam: const [],
    note: 'اتحلل على الموبايل',
  );
}

/// The loudness and brightness curves the animations follow, built from the analysed audio.
Envelope toEnvelope(AnalysisResult r) {
  if (r.rms.isEmpty) {
    return const Envelope(hopSeconds: 0.0232, rms: [], centroid: [], low: []);
  }
  // brightness proxy: how fast the envelope is changing, which tracks attack without another FFT
  final centroid = <double>[];
  var prev = 0.0;
  for (final v in r.rms) {
    centroid.add((v - prev).abs().clamp(0.0, 1.0) * 4);
    prev = v;
  }
  final low = List<double>.filled(r.rms.length, 0.5);
  // smooth the loudness a little so the string does not jitter frame to frame
  final smooth = <double>[];
  var acc = 0.0;
  for (final v in r.rms) {
    acc = acc * 0.6 + v * 0.4;
    smooth.add(acc.clamp(0.0, 1.0));
  }
  return Envelope(
    hopSeconds: r.hopSeconds <= 0 ? 0.0232 : r.hopSeconds,
    rms: smooth,
    centroid: centroid.map((c) => c.clamp(0.0, 1.0)).toList(),
    low: low,
  );
}

/// Best guess at the current beat index, used for the beat lift.
int beatIndexAt(List<double> beats, double position) {
  var i = 0;
  for (var k = 0; k < beats.length; k++) {
    if (position >= beats[k]) {
      i = k;
    } else {
      break;
    }
  }
  return i;
}

double beatPhaseAt(List<double> beats, double position) {
  if (beats.isEmpty) return 0;
  final i = beatIndexAt(beats, position);
  final start = beats[i];
  final end = i + 1 < beats.length ? beats[i + 1] : start + 0.6;
  return ((position - start) / math.max(0.05, end - start)).clamp(0.0, 1.0);
}
