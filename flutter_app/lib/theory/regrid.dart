import '../models/song_analysis.dart';

/// Re-cut a song's bars on a grid the player sets by ear.
///
/// The detector's chord sequence is kept exactly as it was found; only the bar lines move. That is
/// the honest division of labour: the chords come from the audio, the grid comes from the musician
/// when the detector gets it wrong (a tempo octave, a pickup, a first downbeat that is not where
/// the tracker put it). Nothing here invents a chord.
///
/// [beatsPerBar] is in units of the song's own tracked beat: 4 is the analysis as found, 8 makes
/// every bar twice as long (the halved-tempo reading), 2 makes it half as long (the doubled one).
/// [firstDownbeat] is how many of those beats to skip before the first bar line, which is how a
/// pickup is declared.
SongAnalysis regrid(SongAnalysis song, {int beatsPerBar = 4, int firstDownbeat = 0}) {
  if (beatsPerBar <= 0) return song;
  final beatSeconds = 60.0 / song.bpm;
  final barSeconds = beatSeconds * beatsPerBar;
  final offset = beatSeconds * firstDownbeat;

  // every chord segment the analysis found, in time order, including the ones inside a bar
  final segments = <({double start, double end, String chord, double confidence})>[];
  for (final bar in song.bars) {
    final parts = bar.chords;
    if (parts == null || parts.isEmpty) {
      segments.add((start: bar.start, end: bar.end, chord: bar.chord, confidence: bar.confidence));
    } else {
      for (final p in parts) {
        segments.add((start: p.start, end: p.end, chord: p.chord, confidence: p.confidence));
      }
    }
  }
  if (segments.isEmpty) return song;

  final bars = <Bar>[];
  var t = offset;
  var index = 1;
  while (t < song.duration - 1e-6) {
    final end = t + barSeconds;
    final inside = <BarChord>[];
    for (final s in segments) {
      final overlap = (end < s.end ? end : s.end) - (t > s.start ? t : s.start);
      if (overlap <= 0) continue;
      inside.add(BarChord(start: s.start, end: s.end, chord: s.chord, confidence: s.confidence));
    }
    if (inside.isEmpty) {
      t = end;
      index++;
      continue;
    }
    // two segments with the same chord are one segment: a re-cut bar must not print Am7 four
    // times because four analysed bars each held Am7
    final merged = <BarChord>[];
    for (final c in inside) {
      if (merged.isNotEmpty && merged.last.chord == c.chord) {
        merged[merged.length - 1] = BarChord(
            start: merged.last.start, end: c.end, chord: c.chord, confidence: c.confidence);
      } else {
        merged.add(c);
      }
    }
    inside
      ..clear()
      ..addAll(merged);

    // the chord that holds the bar: the one covering the most of it
    var best = inside.first;
    var bestOverlap = -1.0;
    for (final c in inside) {
      final s = c.start < t ? t : c.start;
      final e = c.end > end ? end : c.end;
      final overlap = e - s;
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        best = c;
      }
    }
    bars.add(Bar(
      index: index,
      start: t,
      end: end,
      chord: best.chord,
      confidence: best.confidence,
      chords: inside.length > 1 ? inside : null,
    ));
    t = end;
    index++;
  }

  // the tempo the player's grid implies: the same beat, more or fewer of them to the bar
  final shownBpm = song.bpm * 4.0 / beatsPerBar;
  return song.copyWith(bars: bars).withTempo(shownBpm, beatSeconds);
}
