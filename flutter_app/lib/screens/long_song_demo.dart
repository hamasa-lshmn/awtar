import '../models/envelope.dart';
import '../models/song_analysis.dart';

/// A long song for the frame-rate check: 160 bars of C G Am F, the same shape as a real chart and
/// the length that broke the old sheet. Only the debug start builds it (AWTAR_START=long), so no
/// player ever sees it.
SongAnalysis longDemoSong() {
  const cycle = ['C', 'G', 'Am', 'F'];
  const barSeconds = 2.4;
  const bars = 160;
  final list = <Bar>[];
  for (var i = 0; i < bars; i++) {
    list.add(Bar(
      index: i + 1,
      start: i * barSeconds,
      end: (i + 1) * barSeconds,
      chord: cycle[i % 4],
      confidence: i % 5 == 0 ? 0.35 : 0.8,
    ));
  }
  final beats = <double>[];
  for (var i = 0; i < bars * 4; i++) {
    beats.add(i * barSeconds / 4);
  }
  return SongAnalysis(
    id: 'long-demo',
    title: 'تجربة الطول — 160 بار',
    duration: bars * barSeconds,
    bpm: 100,
    tempoStable: true,
    tempoConfidence: 0.9,
    beats: beats,
    bars: list,
    key: 'C major',
    keyConfidence: 'high',
    sections: const [],
    maqam: const [],
    note: 'صفحة قياس',
  );
}

/// A short chart that changes chord inside the bar, for checking that a split bar is readable at
/// phone width: one bar-long chord, one half-bar split, one bar of four different quarter chords, then the
/// same again. Only the debug start builds it (AWTAR_START=split).
SongAnalysis splitDemoSong() {
  const barSeconds = 2.4;
  final bars = <Bar>[
    Bar(index: 1, start: 0, end: barSeconds, chord: 'C', confidence: 0.9),
    Bar(
      index: 2,
      start: barSeconds,
      end: barSeconds * 2,
      chord: 'Am',
      confidence: 0.8,
      chords: [
        BarChord(start: barSeconds, end: barSeconds * 1.5, chord: 'Am', confidence: 0.8),
        BarChord(start: barSeconds * 1.5, end: barSeconds * 2, chord: 'F', confidence: 0.7),
      ],
    ),
    Bar(
      index: 3,
      start: barSeconds * 2,
      end: barSeconds * 3,
      chord: 'Dm',
      confidence: 0.6,
      chords: [
        BarChord(start: barSeconds * 2, end: barSeconds * 2.25, chord: 'Dm', confidence: 0.6),
        BarChord(start: barSeconds * 2.25, end: barSeconds * 2.5, chord: 'G', confidence: 0.55),
        BarChord(start: barSeconds * 2.5, end: barSeconds * 2.75, chord: 'Am', confidence: 0.5),
        BarChord(start: barSeconds * 2.75, end: barSeconds * 3, chord: 'F', confidence: 0.4),
      ],
    ),
    Bar(index: 4, start: barSeconds * 3, end: barSeconds * 4, chord: 'G', confidence: 0.75),
    Bar(
      index: 5,
      start: barSeconds * 4,
      end: barSeconds * 5,
      chord: 'F',
      confidence: 0.8,
      chords: [
        BarChord(start: barSeconds * 4, end: barSeconds * 4.5, chord: 'F', confidence: 0.8),
        BarChord(start: barSeconds * 4.5, end: barSeconds * 5, chord: 'G', confidence: 0.7),
      ],
    ),
    Bar(index: 6, start: barSeconds * 5, end: barSeconds * 6, chord: 'C', confidence: 0.9),
  ];
  final beats = <double>[for (var i = 0; i < 24; i++) i * barSeconds / 4];
  return SongAnalysis(
    id: 'split-demo',
    title: 'بارات مقسومة',
    duration: barSeconds * 6,
    bpm: 100,
    tempoStable: true,
    tempoConfidence: 0.9,
    beats: beats,
    bars: bars,
    key: 'C major',
    keyConfidence: 'high',
    sections: const [],
    maqam: const [],
    note: 'صفحة قياس',
  );
}

Envelope longDemoEnvelope() {
  final rms = List<double>.generate(16000, (i) => 0.35 + 0.3 * ((i % 40) / 40));
  return Envelope(
    hopSeconds: 0.0232,
    rms: rms,
    centroid: List<double>.filled(rms.length, 0.4),
    low: List<double>.filled(rms.length, 0.5),
  );
}
