// Pure data models produced by the audio analysis pipeline.

class AnalysisResult {
  AnalysisResult({
    required this.bpm,
    required this.beats,
    required this.bars,
    required this.keyName,
    required this.gridConfidence,
    required this.sections,
    required this.duration,
    required this.rms,
    required this.hopSeconds,
    this.monophony = 0,
  });

  final double bpm;
  final List<double> beats;
  final List<AnalyzedBar> bars;
  final String keyName;

  /// How clearly one beat period won the autocorrelation: 1 when the runner-up is far behind, 0
  /// when a second period is as strong as the first. The sheet uses it to say the grid is unsure
  /// rather than quietly printing a wrong one.
  final double gridConfidence;
  final List<AnalyzedSection> sections;
  final double duration;

  /// Loudness per analysis hop, 0..1. The screen uses this instead of a timer, so the string and
  /// the beat react to the file that was actually analysed.
  final List<double> rms;
  final double hopSeconds;

  /// The share of frames whose chroma sits mostly in one pitch class: high for a single line,
  /// near zero for a strummed chord. It is what decides whether a tab can be read off the audio at
  /// all, and it comes from the chroma the chord stage already computed, so it costs nothing extra.
  final double monophony;
}

/// A stretch of a bar that holds one chord. A bar has one segment when the chord lasts the bar,
/// two when it changes halfway, four when it changes on every beat — which is what a lot of real
/// music does, and what a single-chord-per-bar chart silently gets wrong.
class BarSegment {
  BarSegment(
      {required this.start,
      required this.end,
      required this.chord,
      required this.confidence});
  final double start;
  final double end;
  final String chord;
  final double confidence;
}

class AnalyzedBar {
  AnalyzedBar({
    required this.index,
    required this.start,
    required this.end,
    required this.chord,
    required this.confidence,
    List<BarSegment>? segments,
  }) : segments = segments ??
            [
              BarSegment(
                  start: start, end: end, chord: chord, confidence: confidence)
            ];

  final int index;
  final double start;
  final double end;

  /// The chord that holds the most of the bar, for anything that wants one name.
  final String chord;
  final double confidence;
  final List<BarSegment> segments;
}

class AnalyzedSection {
  AnalyzedSection(
      {required this.label, required this.start, required this.end});
  final String label;
  final double start;
  final double end;
}

/// One tempo candidate, with the signals that can tell a real bar from half of one.
///
/// `fit` is the old test (share of chord changes landing on a bar line) and it cannot separate the
/// grids on chord-per-bar piano: a change every 8 beats is a multiple of 4, so both grids score 1.0.
/// The other three measure the thing the old test was standing in for.
class GridSignal {
  const GridSignal({
    required this.bpm,
    required this.fit,
    required this.changesPerBar,
    required this.bassPerBar,
    required this.downbeatContrast,
    required this.barChromaRatio,
    required this.barChromaNext,
    required this.barChromaSkip,
    required this.onsetCoverage,
    required this.smoothShare,
    required this.smoothParity,
    required this.bars,
  });

  final double bpm;
  final double fit;

  /// Chord changes per bar: about 1 when the grid is right, about 0.5 when the bars are half length.
  final double changesPerBar;

  /// Bass-note changes per bar, the same shape of measure on the left hand.
  final double bassPerBar;

  /// How much stronger the downbeats are on one bar parity than the other. On a doubled grid the
  /// real downbeat lands on every second bar, so this is large; on the right grid it is near 1.
  final double downbeatContrast;

  /// One-bar chroma distance over two-bar chroma distance. Near 1 when the harmony changes at every
  /// bar; lower when each bar is half of a chord, which is what a doubled grid would do.
  final double barChromaRatio;

  /// Mean chroma distance to the next bar (one bar away), and to the bar after that (two away).
  final double barChromaNext;
  final double barChromaSkip;

  /// Share of beats that carry an onset above half the average beat onset.
  final double onsetCoverage;

  /// Bar-level chord changes per bar after removing single-beat chord excursions, and the share of
  /// those changes that sit on one bar parity.
  final double smoothShare;
  final double smoothParity;

  final int bars;

  Map<String, Object> toJson() => {
        'bpm': bpm,
        'fit': fit,
        'changesPerBar': changesPerBar,
        'bassPerBar': bassPerBar,
        'downbeatContrast': downbeatContrast,
        'ratio': barChromaRatio,
        'd1': barChromaNext,
        'd2': barChromaSkip,
        'coverage': onsetCoverage,
        'smoothShare': smoothShare,
        'smoothParity': smoothParity,
        'bars': bars,
      };

  @override
  String toString() =>
      'bpm ${bpm.toStringAsFixed(1)} bars $bars fit ${fit.toStringAsFixed(2)} '
      'chg/bar ${changesPerBar.toStringAsFixed(2)} bass/bar ${bassPerBar.toStringAsFixed(2)} '
      'contrast ${downbeatContrast.toStringAsFixed(2)} '
      'd1/d2 ${barChromaRatio.toStringAsFixed(2)} '
      'd1 ${barChromaNext.toStringAsFixed(3)} d2 ${barChromaSkip.toStringAsFixed(3)} '
      'cover ${onsetCoverage.toStringAsFixed(2)} '
      'smooth ${smoothShare.toStringAsFixed(2)}/${smoothParity.toStringAsFixed(2)}';
}


class ChordFrame {
  ChordFrame(this.chord, this.score, [this.margin = 0.0]);
  final String chord;
  final double score;
  final double margin;
}

/// A tempo candidate with the grid it produces, so the decision can keep both.
class TempoCandidate {
  TempoCandidate({
    required this.bpm,
    required this.beats,
    required this.chords,
    required this.signal,
  });

  final double bpm;
  final List<double> beats;
  final List<ChordFrame> chords;
  final GridSignal signal;
}
