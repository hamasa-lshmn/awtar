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

Envelope longDemoEnvelope() {
  final rms = List<double>.generate(16000, (i) => 0.35 + 0.3 * ((i % 40) / 40));
  return Envelope(
    hopSeconds: 0.0232,
    rms: rms,
    centroid: List<double>.filled(rms.length, 0.4),
    low: List<double>.filled(rms.length, 0.5),
  );
}
