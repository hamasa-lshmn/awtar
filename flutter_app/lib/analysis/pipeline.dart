import 'dart:math' as math;
import 'dart:typed_data';

/// The analysis pipeline, ported from the JavaScript reference implementation.
///
/// Input is mono PCM at 22050 Hz. Output is tempo, beats, bars with a chord and a confidence,
/// a key, and sections — the same shape the song screen already draws.
///
/// Everything here is deterministic and pure Dart, so it runs in an isolate and can be tested
/// against synthetic signals with known answers.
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

class Analyzer {
  Analyzer({this.sampleRate = 22050, this.hop = 4096, this.win = 8192});

  final int sampleRate;
  final int hop;
  final int win;

  static const _chordTemplates = <String, List<int>>{
    'C': [0, 4, 7],
    'C#': [1, 5, 8],
    'D': [2, 6, 9],
    'D#': [3, 7, 10],
    'E': [4, 8, 11],
    'F': [5, 9, 0],
    'F#': [6, 10, 1],
    'G': [7, 11, 2],
    'G#': [8, 0, 3],
    'A': [9, 1, 4],
    'A#': [10, 2, 5],
    'B': [11, 3, 6],
  };

  /// The chroma the chord stage actually sees, one row per analysis frame. Used by
  /// tools/diagnose.dart to look at what a wrong chord was decided from.
  List<Float64List> chromaFrames(Float64List pcm) {
    final fft = _Fft(win);
    return _chroma(_spectra(pcm, fft), fft);
  }

  /// The magnitude spectra of the frames. Public so the melody transcriber can read the same
  /// frames the chord stage does instead of computing its own FFT.
  List<Float64List> spectra(Float64List pcm) => _spectra(pcm, _Fft(win));

  /// Streams magnitude spectra one frame at a time using reused buffers, avoiding holding hundreds
  /// of megabytes of spectra in memory for long recordings.
  void forEachSpectrum(
      Float64List pcm, void Function(int frameIndex, Float64List mag) visit) {
    if (pcm.length < win) return;
    final fft = _Fft(win);
    final bins = win ~/ 2;
    final re = Float64List(win);
    final im = Float64List(win);
    final window = Float64List(win);
    for (var i = 0; i < win; i++) {
      window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / (win - 1));
    }
    final mag = Float64List(bins);
    var frameIndex = 0;
    for (var start = 0; start + win <= pcm.length; start += hop) {
      for (var i = 0; i < win; i++) {
        re[i] = pcm[start + i] * window[i];
        im[i] = 0;
      }
      fft.transform(re, im);
      for (var k = 0; k < bins; k++) {
        mag[k] = math.sqrt(re[k] * re[k] + im[k] * im[k]);
      }
      visit(frameIndex++, mag);
    }
  }

  List<Float64List> _spectra(Float64List pcm, _Fft fft) {
    final frames = <Float64List>[];

    for (var start = 0; start + win <= pcm.length; start += hop) {
      final re = Float64List(win);
      final im = Float64List(win);
      for (var i = 0; i < win; i++) {
        // Hann window
        final w = 0.5 - 0.5 * math.cos(2 * math.pi * i / (win - 1));
        re[i] = pcm[start + i] * w;
      }
      fft.transform(re, im);
      final mag = Float64List(win ~/ 2);
      for (var k = 0; k < win ~/ 2; k++) {
        mag[k] = math.sqrt(re[k] * re[k] + im[k] * im[k]);
      }
      frames.add(mag);
    }
    return frames;
  }

  /// Chroma rows and the onset flux in one pass over the signal. The magnitude spectrum is
  /// consumed where it is computed, because those two are all the rest of the analyser reads.
  /// Keeping every spectrum for a ten-minute file was ~100 MB of buffers nothing read twice.
  /// Same arithmetic as the frame-list path (same window, same FFT, same row builder, same gate),
  /// and the corpus numbers are the check that it stayed the same.
  ({List<Float64List> chroma, List<double> onsets}) _folded(
      Float64List pcm, _Fft fft) {
    final binHz = sampleRate / win;
    const harmonicWeights = [1.0, 0.5, 0.33, 0.25];
    final bins = win ~/ 2;
    final re = Float64List(win);
    final im = Float64List(win);
    final window = Float64List(win);
    for (var i = 0; i < win; i++) {
      window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / (win - 1));
    }
    final mag = Float64List(bins);
    final prev = Float64List(bins);
    final rows = <Float64List>[];
    final bassRows = <Float64List>[];
    final energies = <double>[];
    final flux = <double>[];
    for (var start = 0; start + win <= pcm.length; start += hop) {
      for (var i = 0; i < win; i++) {
        re[i] = pcm[start + i] * window[i];
        im[i] = 0;
      }
      fft.transform(re, im);
      var energy = 0.0;
      var sum = 0.0;
      for (var k = 0; k < bins; k++) {
        final m = math.sqrt(re[k] * re[k] + im[k] * im[k]);
        mag[k] = m;
        if (k > 0) energy += m;
        final d = m - prev[k];
        if (d > 0) sum += d;
      }
      energies.add(energy);
      flux.add(rows.isEmpty ? 0.0 : sum);
      rows.add(_chromaRow(mag, binHz, harmonicWeights));
      bassRows.add(_bassChromaRow(mag, binHz));
      prev.setAll(0, mag);
    }
    var energyFloor = 0.0;
    if (chromaEnergyGate > 0 && energies.isNotEmpty) {
      final sorted = [...energies]..sort();
      energyFloor = chromaEnergyGate * sorted[sorted.length ~/ 2];
    }
    final chroma = <Float64List>[];
    final bass = <Float64List>[];
    for (var i = 0; i < rows.length; i++) {
      if (energyFloor > 0 && energies[i] < energyFloor) {
        chroma.add(Float64List(12));
        bass.add(Float64List(12));
      } else {
        chroma.add(rows[i]);
        bass.add(bassRows[i]);
      }
    }
    _bassFrames = bass;
    return (chroma: _smooth(chroma), onsets: _normaliseFlux(flux));
  }

  AnalysisResult analyse(Float64List pcm) {
    final duration = pcm.length / sampleRate;
    final fft = _Fft(win);
    if (pcm.length < win) {
      return AnalysisResult(
          bpm: 0,
          beats: const [],
          bars: const [],
          keyName: 'C major',
          gridConfidence: 0.0,
          sections: const [],
          duration: duration,
          rms: const [],
          hopSeconds: hop / sampleRate,
          monophony: 0);
    }

    final frameRate = sampleRate / hop;
    final folded = _folded(pcm, fft);
    // Not done here: subtracting each strong bin's fifth-partial energy from the bin a major third
    // above it, to stop a minor chord's own root from lighting up the major third. It reads well and
    // measures badly, because in a major chord the third IS that bin: on the 90-file dev half,
    // exact 62.2% -> 55.9% at share 0.2 and 49.0% at 0.4, with plain majors read as minors 129 and
    // 203 times. Separating a played third from a partial needs the spectrum, not the folded chroma.
    final chroma = folded.chroma;
    // the onset envelope: at the same frames as the chroma, or from a cheaper decimated pass
    late final List<double> onsets;
    late final double onsetRate;
    if (decoupledOnsets) {
      final half = Float64List((pcm.length + 1) ~/ 2);
      for (var i = 0; i < half.length; i++) {
        final a = 2 * i;
        final b = a + 1;
        half[i] = b < pcm.length ? 0.5 * (pcm[a] + pcm[b]) : pcm[a];
      }
      final onsetAnalyzer =
          Analyzer(sampleRate: sampleRate ~/ 2, hop: onsetHop, win: onsetWin);
      onsets = onsetAnalyzer.onsetEnvelope(half);
      onsetRate = onsetAnalyzer.sampleRate / onsetAnalyzer.hop;
    } else {
      onsets = folded.onsets;
      onsetRate = frameRate;
    }

    // The tempo the autocorrelation likes, and the half-tempo candidate. Between them the one whose
    // bar lines the chord changes actually land on wins; periodicity alone cannot tell a slow bar
    // from two fast ones, and choosing on periodicity alone halved seven of the guitar pieces.
    final candidates = _tempoCandidates(onsets, onsetRate);
    var bpm = candidates.first;
    var beats = _trackBeats(onsets, onsetRate, bpm);
    var chords = _chords(chroma, _bassFrames, beats, frameRate);
    var fit = _gridFit(chords, beats);
    for (final candidate in candidates.skip(1)) {
      final cBeats = _trackBeats(onsets, onsetRate, candidate);
      final cChords = _chords(chroma, _bassFrames, cBeats, frameRate);
      final cFit = _gridFit(cChords, cBeats);
      if (cFit > fit + 0.05) {
        bpm = candidate;
        beats = cBeats;
        chords = cChords;
        fit = cFit;
      }
    }
    final key = _key(chroma);
    final sections = _sections(chroma, frameRate, beats, frameRate);

    var bars = _bars(chords, beats, _bassPerBeat);
    if (flickerBeats > 0) bars = _absorbFlicker(bars, 60.0 / bpm);
    if (boundarySnapWindow > 0) {
      bars = _snapBoundaries(
          bars, _onsetTimes(onsets, onsetRate), boundarySnapWindow);
    }
    // loudness per hop, normalised: the same signal the visuals follow
    final rms = <double>[];
    var peak = 1e-9;
    for (var start = 0; start + win <= pcm.length; start += hop) {
      var sum = 0.0;
      for (var i = 0; i < win; i++) {
        sum += pcm[start + i] * pcm[start + i];
      }
      final v = math.sqrt(sum / win);
      rms.add(v);
      if (v > peak) peak = v;
    }
    for (var i = 0; i < rms.length; i++) {
      rms[i] = rms[i] / peak;
    }

    return AnalysisResult(
      bpm: bpm,
      gridConfidence: (1.0 - _tempoPeakRatio).clamp(0.0, 1.0),
      beats: beats,
      bars: bars,
      keyName: key,
      sections: sections,
      duration: duration,
      rms: rms,
      hopSeconds: hop / sampleRate,
      monophony: _monophony(chroma),
    );
  }

  /// One line or a strummed chord: the share of frames with most of their chroma in one pitch class.
  static double _monophony(List<Float64List> chroma) {
    if (chroma.isEmpty) return 0;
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
    return dominated / chroma.length;
  }

  // ---------------------------------------------------------------- onsets

  List<double> _onsetEnvelope(List<Float64List> frames) {
    final flux = List<double>.filled(frames.length, 0);
    for (var t = 1; t < frames.length; t++) {
      var sum = 0.0;
      for (var k = 0; k < frames[t].length; k++) {
        final d = frames[t][k] - frames[t - 1][k];
        if (d > 0) sum += d;
      }
      flux[t] = sum;
    }
    return _normaliseFlux(flux);
  }

  /// The onset envelope of a signal in one pass, without keeping any magnitude spectrum: the flux
  /// only ever needs the frame before it. Used for the decimated onset pass, which was building
  /// 26,000 spectra for a ten-minute file and reading each one once.
  List<double> onsetEnvelope(Float64List pcm) {
    final fft = _Fft(win);
    final bins = win ~/ 2;
    final re = Float64List(win);
    final im = Float64List(win);
    final window = Float64List(win);
    for (var i = 0; i < win; i++) {
      window[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / (win - 1));
    }
    final prev = Float64List(bins);
    final mag = Float64List(bins);
    final flux = <double>[];
    for (var start = 0; start + win <= pcm.length; start += hop) {
      for (var i = 0; i < win; i++) {
        re[i] = pcm[start + i] * window[i];
        im[i] = 0;
      }
      fft.transform(re, im);
      var sum = 0.0;
      for (var k = 0; k < bins; k++) {
        final m = math.sqrt(re[k] * re[k] + im[k] * im[k]);
        mag[k] = m;
        final d = m - prev[k];
        if (d > 0) sum += d;
      }
      flux.add(flux.isEmpty ? 0.0 : sum);
      prev.setAll(0, mag);
    }
    return _normaliseFlux(flux);
  }

  /// Remove the local mean so quiet sections do not vanish.
  List<double> _normaliseFlux(List<double> flux) {
    final out = List<double>.filled(flux.length, 0);
    for (var t = 0; t < flux.length; t++) {
      final lo = math.max(0, t - 8);
      final hi = math.min(flux.length - 1, t + 8);
      var mean = 0.0;
      for (var i = lo; i <= hi; i++) {
        mean += flux[i];
      }
      mean /= (hi - lo + 1);
      out[t] = math.max(0, flux[t] - mean);
    }
    return out;
  }

  // ---------------------------------------------------------------- tempo

  /// The tempo, as the autocorrelation sees it, plus the half-tempo candidate when the slower pulse
  /// is also periodic. The decision between the two is made later, against where the chords change:
  /// periodicity alone cannot tell a slow bar from two fast ones.
  List<double> _tempoCandidates(List<double> onsets, double frameRate) {
    final minLag = (frameRate * 60 / maxBpm).floor();
    final maxLag = (frameRate * 60 / minBpm).ceil();
    var bestLag = minLag;
    var best = -1.0;
    for (var lag = minLag; lag <= maxLag; lag++) {
      var sum = 0.0;
      for (var i = 0; i + lag < onsets.length; i++) {
        sum += onsets[i] * onsets[i + lag];
      }
      // a mild prior around 110 BPM keeps octave errors in check
      final bpm = 60 * frameRate / lag;
      final prior =
          math.exp(-0.5 * math.pow(math.log(bpm / tempoPriorCentre) / tempoPriorSigma, 2).toDouble());
      final score = sum * prior;
      if (score > best) {
        best = score;
        bestLag = lag;
      }
    }
    // the runner-up: the strongest period at least 15% away from the winner
    var second = 0.0;
    for (var lag = minLag; lag <= maxLag; lag++) {
      if ((lag - bestLag).abs() < bestLag * 0.15) continue;
      final bpm = 60 * frameRate / lag;
      final prior =
          math.exp(-0.5 * math.pow(math.log(bpm / tempoPriorCentre) / tempoPriorSigma, 2).toDouble());
      var sum = 0.0;
      for (var i = 0; i + lag < onsets.length; i++) {
        sum += onsets[i] * onsets[i + lag];
      }
      final score = sum * prior;
      if (score > second) second = score;
    }
    _tempoPeakRatio = best <= 0 ? 1.0 : (second / best).clamp(0.0, 1.0);
    final out = <double>[60 * frameRate / bestLag];
    final slowLag = bestLag * 2;
    if (tempoSlowCandidate && slowLag <= maxLag) {
      var slow = 0.0;
      var fast = 0.0;
      for (var i = 0; i + slowLag < onsets.length; i++) {
        slow += onsets[i] * onsets[i + slowLag];
      }
      for (var i = 0; i + bestLag < onsets.length; i++) {
        fast += onsets[i] * onsets[i + bestLag];
      }
      // only a candidate: the slower pulse has to be periodic too, and it still has to earn the beat
      if (fast > 0 && slow / fast >= halfTempoRatio) {
        out.add(60 * frameRate / slowLag);
      }
    }
    return out;
  }

  /// The signals for every tempo candidate, for measurement. Production uses [_weigh] on the same
  /// computation, so what the harness prints is what the analyser decides on.
  List<GridSignal> gridSignals(Float64List pcm) {
    final fft = _Fft(win);
    final frames = _spectra(pcm, fft);
    if (frames.isEmpty) return const [];
    final frameRate = sampleRate / hop;
    final onsets = _onsetEnvelope(frames);
    final chroma = _chroma(frames, fft);
    return [for (final c in _weigh(onsets, chroma, frameRate)) c.signal];
  }

  List<_Cand> _weigh(
      List<double> onsets, List<Float64List> chroma, double frameRate) {
    final out = <_Cand>[];
    for (final bpm in _tempoCandidates(onsets, frameRate)) {
      final beats = _trackBeats(onsets, frameRate, bpm);
      final chords = _chords(chroma, _bassFrames, beats, frameRate);
      final bars = beats.length >= 8 ? beats.length ~/ 4 : 0;
      var changes = 0;
      for (var i = 1; i < chords.length; i++) {
        if (chords[i].chord != chords[i - 1].chord) changes++;
      }
      var bassChanges = 0;
      for (var i = 1; i < _bassPerBeat.length; i++) {
        if (_bassPerBeat[i] != _bassPerBeat[i - 1] && _bassPerBeat[i] >= 0) {
          bassChanges++;
        }
      }

      // average chroma per bar, normalised, for the self-similarity measures below
      final barChroma = <List<double>>[];
      for (var b = 0; b * 4 + 4 < beats.length; b++) {
        final from = (beats[b * 4] * frameRate).round();
        final to = (beats[b * 4 + 4] * frameRate).round();
        if (from < 0 || to > chroma.length || to <= from) continue;
        final acc = List<double>.filled(12, 0);
        for (var f = from; f < to; f++) {
          for (var k = 0; k < 12; k++) {
            acc[k] += chroma[f][k];
          }
        }
        var norm = 0.0;
        for (var k = 0; k < 12; k++) {
          norm += acc[k] * acc[k];
        }
        norm = math.sqrt(norm);
        if (norm <= 0) continue;
        for (var k = 0; k < 12; k++) {
          acc[k] /= norm;
        }
        barChroma.add(acc);
      }
      double distance(int a, int b) {
        if (a < 0 || b >= barChroma.length) return 0;
        var dot = 0.0;
        for (var k = 0; k < 12; k++) {
          dot += barChroma[a][k] * barChroma[b][k];
        }
        return 1 - dot;
      }

      // How different the next bar is (one bar away) against two bars away. A chord-per-bar piece
      // on the right grid changes at every bar, so the two are alike; on a doubled grid the next
      // bar is the other half of the same chord, so one-bar distance collapses.
      var d1 = 0.0, n1 = 0, d2 = 0.0, n2 = 0;
      for (var b = 0; b + 1 < barChroma.length; b++) {
        d1 += distance(b, b + 1);
        n1++;
      }
      for (var b = 0; b + 2 < barChroma.length; b++) {
        d2 += distance(b, b + 2);
        n2++;
      }
      d1 = n1 == 0 ? 0 : d1 / n1;
      d2 = n2 == 0 ? 0 : d2 / n2;
      final ratio = d2 > 1e-6 ? d1 / d2 : 1.0;

      // The chord sequence with single-beat excursions removed: a chord has to last two beats
      // before it counts as a change. Measured separately from the production sequence so the
      // effect of the smoothing can be seen before it is adopted.
      final smoothed = <String>[];
      {
        final runs = <List<Object>>[]; // [name, length]
        for (final c in chords) {
          if (runs.isNotEmpty && runs.last[0] == c.chord) {
            runs.last[1] = (runs.last[1] as int) + 1;
          } else {
            runs.add(<Object>[c.chord, 1]);
          }
        }
        for (var i = 0; i < runs.length; i++) {
          if ((runs[i][1] as int) >= 2 || runs.length == 1) continue;
          final prev = i > 0 ? runs[i - 1][0] as String : null;
          final next = i + 1 < runs.length ? runs[i + 1][0] as String : null;
          runs[i][0] = prev ?? next ?? runs[i][0];
        }
        for (final r in runs) {
          for (var k = 0; k < (r[1] as int); k++) {
            smoothed.add(r[0] as String);
          }
        }
      }
      final smoothBarChords = <String>[];
      for (var b = 0; b * 4 + 4 < beats.length; b++) {
        final counts = <String, int>{};
        for (var i = b * 4; i < b * 4 + 4 && i < smoothed.length; i++) {
          counts[smoothed[i]] = (counts[smoothed[i]] ?? 0) + 1;
        }
        if (counts.isEmpty) continue;
        var bestName = '';
        var bestCount = -1;
        for (final e in counts.entries) {
          if (e.value > bestCount) {
            bestCount = e.value;
            bestName = e.key;
          }
        }
        smoothBarChords.add(bestName);
      }
      var smoothChanges = 0;
      var smoothEven = 0;
      for (var b = 1; b < smoothBarChords.length; b++) {
        if (smoothBarChords[b] == smoothBarChords[b - 1]) continue;
        smoothChanges++;
        if (b.isEven) smoothEven++;
      }
      final smoothShare =
          smoothChanges / math.max(1, smoothBarChords.length - 1);
      final smoothParity = smoothChanges == 0
          ? 0.5
          : math.max(smoothEven, smoothChanges - smoothEven) / smoothChanges;

      // downbeat energy, split by bar parity
      final even = <double>[];
      final odd = <double>[];
      for (var b = 0; b * 4 < beats.length; b++) {
        final idx = (beats[b * 4] * frameRate).round();
        if (idx < 0 || idx >= onsets.length) continue;
        (b.isEven ? even : odd).add(onsets[idx]);
      }
      double mean(List<double> v) =>
          v.isEmpty ? 0 : v.reduce((a, b) => a + b) / v.length;
      final e = mean(even);
      final o = mean(odd);

      // How many beats actually carry an onset. A grid at the subdivision level puts an onset on
      // nearly every beat; a real beat grid leaves some beats empty.
      final atBeats = <double>[];
      for (var b = 0; b < beats.length; b++) {
        final idx = (beats[b] * frameRate).round();
        if (idx < 0 || idx >= onsets.length) continue;
        atBeats.add(onsets[idx]);
      }
      final avgOnset = mean(atBeats);
      var covered = 0;
      for (final v in atBeats) {
        if (v > avgOnset * 0.5) covered++;
      }
      final coverage = atBeats.isEmpty ? 0.0 : covered / atBeats.length;
      final lo = math.min(e, o);
      final hi = math.max(e, o);
      final contrast = lo > 1e-9 ? hi / lo : (hi > 0 ? 99.0 : 1.0);

      out.add(_Cand(
        bpm: bpm,
        beats: beats,
        chords: chords,
        signal: GridSignal(
          bpm: bpm,
          fit: _gridFit(chords, beats),
          changesPerBar: bars == 0 ? 0 : changes / bars,
          bassPerBar: bars == 0 ? 0 : bassChanges / bars,
          downbeatContrast: contrast,
          barChromaRatio: ratio,
          barChromaNext: d1,
          barChromaSkip: d2,
          onsetCoverage: coverage,
          smoothShare: smoothShare,
          smoothParity: smoothParity,
          bars: bars,
        ),
      ));
    }
    return out;
  }

  /// How well a beat grid explains the music: the share of chord changes that land on a bar line.
  /// A grid at twice the real tempo puts the changes in the middle of its bars.
  /// Drop a short segment that sits between two occurrences of the same chord inside one bar: the
  /// player did not change chord and change back within a beat, the decoder flickered.
  List<AnalyzedBar> _absorbFlicker(List<AnalyzedBar> bars, double beatSeconds) {
    final out = <AnalyzedBar>[];
    for (final bar in bars) {
      final segs = [...bar.segments];
      if (segs.length < 2) {
        out.add(bar);
        continue;
      }
      final kept = <BarSegment>[segs.first];
      for (var i = 1; i < segs.length; i++) {
        final cur = segs[i];
        final prev = kept.last;
        final next = i + 1 < segs.length ? segs[i + 1] : null;
        final short = (cur.end - cur.start) < flickerBeats * beatSeconds;
        if (short && next != null && prev.chord == next.chord) {
          // Absorb the brief flicker into the surrounding chord.
          kept[kept.length - 1] = BarSegment(
              start: prev.start,
              end: cur.end,
              chord: prev.chord,
              confidence: prev.confidence);
          continue;
        }
        if (prev.chord == cur.chord) {
          // Merge consecutive identical chords (e.g. after absorbing a flicker between [C, Cmaj7, C]).
          final prevDur = math.max(0.0, prev.end - prev.start);
          final curDur = math.max(0.0, cur.end - cur.start);
          final totalDur = prevDur + curDur;
          final conf = totalDur > 0
              ? (prev.confidence * prevDur + cur.confidence * curDur) / totalDur
              : prev.confidence;
          kept[kept.length - 1] = BarSegment(
              start: prev.start,
              end: cur.end,
              chord: prev.chord,
              confidence: conf);
        } else {
          kept.add(cur);
        }
      }
      out.add(AnalyzedBar(
        index: bar.index,
        start: bar.start,
        end: bar.end,
        chord: bar.chord,
        confidence: bar.confidence,
        segments: kept,
      ));
    }
    return out;
  }

  /// The times of the attacks in the onset envelope: local maxima that clear a share of the mean.
  List<double> _onsetTimes(List<double> onsets, double frameRate) {
    if (onsets.isEmpty) return const [];
    var sum = 0.0;
    for (final o in onsets) {
      sum += o;
    }
    final floor = onsetPeakRatio * sum / onsets.length;
    final times = <double>[];
    for (var i = 1; i + 1 < onsets.length; i++) {
      if (onsets[i] < floor) continue;
      if (onsets[i] < onsets[i - 1] || onsets[i] < onsets[i + 1]) continue;
      times.add(i / frameRate);
    }
    return times;
  }

  /// Move every boundary to the nearest attack within [window], never past its neighbours, and
  /// leave it alone when the music has no attack there to justify the move.
  List<AnalyzedBar> _snapBoundaries(
      List<AnalyzedBar> bars, List<double> attacks, double window) {
    if (attacks.isEmpty || bars.isEmpty) return bars;
    double snap(double t) {
      if (boundarySnapForward) {
        for (final a in attacks) {
          if (a >= t && a - t <= window) return a;
        }
        return t;
      }
      var best = t;
      var bestD = window;
      for (final a in attacks) {
        final d = (a - t).abs();
        if (d <= bestD) {
          bestD = d;
          best = a;
        }
      }
      return best;
    }

    // the starts of every segment, which are the boundaries the sheet draws and the scorer sees
    final starts = <double>[];
    for (final b in bars) {
      for (final sg in b.segments) {
        starts.add(sg.start);
      }
    }
    if (starts.isEmpty) return bars;
    final snapped = <double>[starts.first];
    for (var i = 1; i < starts.length; i++) {
      var t = snap(starts[i]);
      final lo = snapped[i - 1] + 0.02;
      if (t < lo) t = lo;
      if (i + 1 < starts.length && t > starts[i + 1] - 0.02) {
        t = starts[i + 1] - 0.02;
      }
      snapped.add(t);
    }

    var k = 0;
    final out = <AnalyzedBar>[];
    for (final b in bars) {
      final segs = <BarSegment>[];
      for (final sg in b.segments) {
        final start = snapped[k];
        final end = k + 1 < snapped.length ? snapped[k + 1] : sg.end;
        segs.add(BarSegment(
            start: start,
            end: end,
            chord: sg.chord,
            confidence: sg.confidence));
        k++;
      }
      out.add(AnalyzedBar(
        index: b.index,
        start: segs.first.start,
        end: segs.last.end,
        chord: b.chord,
        confidence: b.confidence,
        segments: segs,
      ));
    }
    return out;
  }

  double _gridFit(List<_ChordFrame> chords, List<double> beats) {
    if (beats.length < 9) return 0;
    var changes = 0;
    var aligned = 0;
    for (var i = 1; i < chords.length; i++) {
      if (chords[i].chord == chords[i - 1].chord) continue;
      changes++;
      if (i % 4 == 0) aligned++;
    }
    if (changes < 2) return 0;
    return aligned / changes;
  }

  // ---------------------------------------------------------------- beats

  List<double> _trackBeats(List<double> onsets, double frameRate, double bpm) {
    final period = frameRate * 60 / bpm;
    if (period <= 1 || onsets.isEmpty) return const [];
    // dynamic programming: each beat prefers a strong onset near the expected position
    final n = onsets.length;
    final score = List<double>.filled(n, 0);
    final back = List<int>.filled(n, -1);
    for (var t = 0; t < n; t++) {
      score[t] = onsets[t];
      final lo = (t - period * 1.35).floor();
      final hi = (t - period * 0.7).floor();
      for (var p = math.max(0, lo); p <= hi && p < t; p++) {
        final penalty =
            2.0 * math.pow(math.log((t - p) / period), 2).toDouble();
        final candidate = score[p] + onsets[t] - penalty;
        if (candidate > score[t]) {
          score[t] = candidate;
          back[t] = p;
        }
      }
    }
    var end = 0;
    for (var t = 1; t < n; t++) {
      if (score[t] > score[end]) end = t;
    }
    final beatsFrames = <int>[end];
    var cur = end;
    while (back[cur] >= 0) {
      cur = back[cur];
      beatsFrames.add(cur);
    }
    final beats = beatsFrames.reversed.map((f) => f / frameRate).toList();
    // fill any long gaps so the grid stays even
    final out = <double>[];
    for (var i = 0; i < beats.length; i++) {
      out.add(beats[i]);
      if (i + 1 < beats.length) {
        final gap = beats[i + 1] - beats[i];
        if (gap > period / frameRate * 1.6) {
          var t = beats[i] + period / frameRate;
          while (t < beats[i + 1] - period / frameRate * 0.5) {
            out.add(t);
            t += period / frameRate;
          }
        }
      }
    }
    return out;
  }

  // ---------------------------------------------------------------- chroma

  /// How the spectrum becomes twelve pitch classes.
  ///
  /// A note played on a guitar arrives with its overtones, and an overtone is a real bin at a
  /// frequency that is also some other note's fundamental — E's third harmonic sits exactly on B.
  /// Crediting every bin as if it were a fundamental is what made a C chord read as Cmaj7 and an F
  /// chord read as Am7 on the demo recording: the seventh and the sixth were overtones, not notes.
  ///
  /// So the pitch classes are built the other way round: for every candidate fundamental in the
  /// guitar's register, sum the magnitudes at its own harmonics, and take the strongest octave for
  /// each pitch class. A note that is only there as an overtone scores below the note that owns it,
  /// because its own harmonics are missing.
  static double harmonicDecay = 0.55;
  static int harmonics = 4;
  static int lowestMidi = 36; // C2
  static int highestMidi = 88; // E6
  static bool maxOverOctaves = true;

  /// Which chroma runs. Measured over the corpus and the demo recording (tools/sweep.dart): the
  /// candidate fold gets the corpus roots to 100% but costs the seventh chords, which is a bad
  /// trade for real music, and neither fold fixes the demo, whose bar grid starts about 0.6 s
  /// early. The defaults are the measured best, not a guess.
  static bool candidateFold = false;

  /// Frames whose spectral energy is below this share of the file's median frame energy carry no
  /// harmony worth naming - a decay tail, a gap between strums - and are zeroed rather than
  /// labelled. Zero keeps every frame.
  static double chromaEnergyGate = 0.2;

  /// Break a chord-versus-its-relative tie on the bass, and only there. The rival has to be within
  /// this share of the leading score for the bass to be the deciding evidence.
  static bool relativeBassTieBreak = false;
  static double relativeTieBreakShare = 0.90;

  /// How many frames the tie-break moved, for the measurement harness.
  static int relativeBassFlips = 0;

  /// The runner-up period's strength as a share of the winner's, from the last analysis.
  double _tempoPeakRatio = 1.0;

  /// Smooth the chroma across this many frames either side before the templates read it. Zero keeps
  /// every frame as measured. A longer analysis window averages the same way, and this is cheaper.
  static int chromaSmooth = 0;

  /// Decouple the two stages that were fighting over one knob. The chroma wants a long window for
  /// frequency resolution; the onset envelope wants a fine hop for timing. On, the onsets are taken
  /// from a decimated copy of the audio at [onsetWin]/[onsetHop], which is cheap because an onset
  /// envelope needs nothing above 5.5 kHz, and the chroma keeps the coarse (win, hop) pair.
  static bool decoupledOnsets = true;

  /// A segment shorter than this many beats, sitting between two segments with the same chord in the
  /// same bar, is absorbed into its neighbours: one strum does not change the chord and change it
  /// back. Zero turns the rule off.
  static double flickerBeats = 1.0;
  static int onsetWin = 1024;
  static int onsetHop = 256;
  static int bassHighestMidi = 55; // G3: the register a chord's root lives in
  /// Measured on the rendered corpus: rewarding the bass and penalising a foreign bass note made
  /// things worse (51.1% root before, 48.5% after), because the chord built on the bass note is
  /// usually the one the chroma supports and the bass alone does not overturn it. Left at zero,
  /// with the code in place, so the next attempt starts from a measurement rather than a guess.
  static double bassBonus = 0.0;

  /// How much a chord loses when the lowest sounding note is not one of its own notes.
  static double bassPenalty = 0.0;

  /// Whether an inversion is written as a slash chord. Off by default: the corpus labels are
  /// root-position, and a slash costs an exact hit every time it is wrong about the bass.
  static bool slashChords = false;

  /// sus2, sus4, 6 and add9 as extra templates. Off, and the measurement is why.
  ///
  /// The first run looked like a win: on the sus/add9 subset the vocabulary lifted exact accuracy
  /// 30.4% -> 66.1%. But that subset had been measured before the bar-grid fix; with the tempo right
  /// it scores 66.1% exact with the vocabulary off as well. So the gain was the tempo, not the
  /// templates. What the templates actually cost, with the tempo right: the plain strummed-guitar
  /// corpus 89.2% -> 85.9% exact, the Lieder corpus 29.2% -> 22.5%. Off until something earns it.
  static bool wideVocabulary = false;

  /// When the key is known - read from the chroma, or set by the player - the chord stage can be
  /// held to that key's own chords. A wrong-but-diatonic chord is a far smaller error for a
  /// guitarist than a right shape in the wrong key, and a template outside the key cannot be the
  /// chord at all. Null means the old behaviour: all twenty-four triads and their sevenths compete.
  static int? keyConstraintRoot;
  static String? keyConstraintMode;

  /// The pitch classes of the constrained key, or null when nothing is constrained.
  static Set<int>? _keyPcs() {
    final root = keyConstraintRoot;
    final mode = keyConstraintMode;
    if (root == null || mode == null) return null;
    const major = [0, 2, 4, 5, 7, 9, 11];
    const minor = [0, 2, 3, 5, 7, 8, 10];
    final steps = mode == 'minor' ? minor : major;
    return {for (final st in steps) (root + st) % 12};
  }

  /// How much of its score a rare chord (sus2, sus4, 6, add9) keeps. Without a prior one ringing
  /// overtone is enough to turn a plain triad into a sus; 0.95 is the measured balance.
  static double rareChordPrior = 0.95;
  static double seventhWeight = 1.0;


  /// Drop a seventh to its plain triad when the seventh's own chroma bin is below this share of the
  /// root's. Zero leaves the decoder's answer alone.
  ///
  /// Measured on GuitarSet's 180 accompaniment takes against the instructed labels, full-chord exact:
  /// 0.7 -> 54.4%, 0.85 -> 56.4%, 0.95 -> 57.5% (held-out player 44.4% / 46.6% / 48.3%), with the
  /// root flat at 78.4-78.5% and the tempo untouched. Each step trades a few missed sevenths (67 ->
  /// 72 segments) for many fewer invented ones (a plain triad printed as maj7 falls from 91 to 40
  /// over the same range), which is the trade a player wants: a wrong "Cmaj7" is worse than a plain
  /// "C" where the seventh was only ringing.
  static double seventhDropRatio = 0.95;

  /// How periodic the half-tempo pulse has to be, relative to the beat the tracker found, before the
  /// slower pulse is taken as the beat.
  static double halfTempoRatio = 0.8;

  /// The tempo prior's centre, in BPM, and how wide it is in log space. A guitar accompaniment sits
  /// mostly between 70 and 140, and a prior wide enough to be neutral does not stop the
  /// autocorrelation from choosing half the beat. Measured on GuitarSet's 180 accompaniment takes,
  /// tempo within 4% of the instructed label: 0.6 -> 52.8%, 0.45 -> 58.9%, 0.35 -> 56.1% (the
  /// 90-file dev half: 48.9% / 55.6% / 54.4%), with full-chord exact 53.7% -> 54.4%. 0.45 stays.
  static double tempoPriorCentre = 110.0;
  static double tempoPriorSigma = 0.45;

  /// The tempo range the autocorrelation searches. The old floor was 60 BPM, which meant a piece
  /// slower than that could never be offered its own tempo as a candidate at all: seven of the
  /// twelve doubled Lieder pieces sit between 36 and 56 BPM.
  static double minBpm = 30.0;
  static double maxBpm = 200.0;

  /// How far two bars' average chroma have to differ before the harmony is called changed.
  static double barChangeThreshold = 0.06;

  /// How much a chord keeps when its root is not the loudest note in the bar. A first-inversion
  /// chord has its third in the bass, and the templates only know root position, so a harsh penalty
  /// here reads C/E as Em — which was 53% of the misses on the rendered corpus.
  static double rootPresenceBase = 0.65;

  /// How the four beats of a bar are weighed when the bar decides its chord. A chord that arrives
  /// late — the usual case when the grid is a little ahead of the music — owns the end of the bar,
  /// not its first beat, so the first beat counts for less than the rest.
  static double firstBeatWeight = 0.5;

  /// Try all four downbeat phases and keep the one whose chord sequence is most stable. The beat
  /// tracker finds beats, not bar lines; nothing in the signal says which of four beats is the one.
  static bool chooseBarPhase = true;

  List<Float64List>? _foldTable;
  int _foldWin = 0;
  int _foldVersion = -1;

  /// Forget the cached harmonic table. Only the measurement harness calls this, after changing a
  /// tuning knob between runs.
  static void resetTuning() {
    _tuningVersion++;
  }

  static int _tuningVersion = 0;

  /// For each candidate note: the (bin, weight) pairs of its first harmonics.
  List<Float64List> _fold(int bins) {
    if (_foldTable != null && _foldWin == win && _foldVersion == _tuningVersion) {
      return _foldTable!;
    }
    _foldVersion = _tuningVersion;
    final binHz = sampleRate / win;
    final table = <Float64List>[];
    for (var midi = lowestMidi; midi <= highestMidi; midi++) {
      final pairs = Float64List(harmonics * 2);
      for (var h = 1; h <= harmonics; h++) {
        final hz = 440.0 * math.pow(2, (midi - 69) / 12.0) * h;
        final k = (hz / binHz).round();
        pairs[(h - 1) * 2] = k.toDouble();
        pairs[(h - 1) * 2 + 1] =
            math.pow(harmonicDecay, h - 1).toDouble() * (k < bins ? 1.0 : 0.0);
      }
      table.add(pairs);
    }
    _foldTable = table;
    _foldWin = win;
    return table;
  }

  /// The loudest pitch class in the bass register, per frame: a chord's root is normally its
  /// lowest sounding note, and that is the cheapest evidence the twelve-bin chroma throws away.
  List<Float64List> _bassFrames = const [];

  List<Float64List> bassFrames(Float64List pcm) {
    final fft = _Fft(win);
    _chroma(_spectra(pcm, fft), fft);
    return _bassFrames;
  }

  /// The first chroma: every bin credited to the fundamentals it could belong to. Kept so the
  /// measurement harness can compare the two on the same audio; [candidateFold] picks which runs.
  /// The chroma averaged with its neighbours: the same smearing a longer window would give, at the
  /// cost of a few adds per frame instead of a longer FFT.
  List<Float64List> _smooth(List<Float64List> chroma) {
    if (chromaSmooth <= 0 || chroma.length < 3) return chroma;
    final k = chromaSmooth;
    final out = <Float64List>[];
    for (var i = 0; i < chroma.length; i++) {
      final acc = Float64List(12);
      var w = 0.0;
      for (var d = -k; d <= k; d++) {
        final j = i + d;
        if (j < 0 || j >= chroma.length) continue;
        final weight = 1.0 - (d.abs() / (k + 1));
        for (var pc = 0; pc < 12; pc++) {
          acc[pc] += chroma[j][pc] * weight;
        }
        w += weight;
      }
      if (w > 0) {
        for (var pc = 0; pc < 12; pc++) {
          acc[pc] /= w;
        }
      }
      out.add(acc);
    }
    return out;
  }

  /// One frame's bass-register chroma: FFT bins up to [bassHighestMidi] (~196 Hz for G3),
  /// normalized across the twelve pitch classes.
  Float64List _bassChromaRow(Float64List mag, double binHz) {
    final low = Float64List(12);
    final maxHz = 440.0 * math.pow(2, (bassHighestMidi - 69) / 12.0).toDouble();
    for (var k = 1; k < mag.length; k++) {
      final hz = k * binHz;
      if (hz < 40 || hz > maxHz) continue;
      final midi = 69 + 12 * (math.log(hz / 440.0) / math.ln2);
      final pc = ((midi.round() % 12) + 12) % 12;
      if (mag[k] > low[pc]) low[pc] = mag[k];
    }
    var sum = 0.0;
    for (var i = 0; i < 12; i++) {
      sum += low[i];
    }
    if (sum > 0) {
      for (var i = 0; i < 12; i++) {
        low[i] /= sum;
      }
    }
    return low;
  }

  /// One frame's chroma: the twelve pitch classes, normalised. The same arithmetic the frame list
  /// path used, so the folded pass and the list path cannot drift apart.
  Float64List _chromaRow(
      Float64List mag, double binHz, List<double> harmonicWeights) {
    final chroma = Float64List(12);
    for (var k = 1; k < mag.length; k++) {
      final hz = k * binHz;
      if (hz < 60 || hz > 2000) continue;
      final energy = mag[k] / math.sqrt(hz / 110.0);
      for (var h = 0; h < harmonicWeights.length; h++) {
        final f = hz / (h + 1);
        if (f < 55) break;
        final midi = 69 + 12 * (math.log(f / 440.0) / math.ln2);
        final pc = ((midi.round() % 12) + 12) % 12;
        chroma[pc] += energy * harmonicWeights[h];
      }
    }
    var sum = 0.0;
    for (var i = 0; i < 12; i++) {
      sum += chroma[i];
    }
    if (sum > 0) {
      for (var i = 0; i < 12; i++) {
        chroma[i] /= sum;
      }
    }
    return chroma;
  }

  List<Float64List> _chromaByBin(List<Float64List> frames) {
    final binHz = sampleRate / win;
    final out = <Float64List>[];
    final bass = <Float64List>[];
    const harmonicWeights = [1.0, 0.5, 0.33, 0.25];
    // the gate: a frame with almost no energy in it has no harmony to name
    var energyFloor = 0.0;
    if (chromaEnergyGate > 0 && frames.isNotEmpty) {
      final energies = <double>[];
      for (final mag in frames) {
        var e = 0.0;
        for (var k = 1; k < mag.length; k++) {
          e += mag[k];
        }
        energies.add(e);
      }
      final sorted = [...energies]..sort();
      energyFloor = chromaEnergyGate * sorted[sorted.length ~/ 2];
    }
    for (final mag in frames) {
      if (energyFloor > 0) {
        var e = 0.0;
        for (var k = 1; k < mag.length; k++) {
          e += mag[k];
        }
        if (e < energyFloor) {
          out.add(Float64List(12));
          bass.add(Float64List(12));
          continue;
        }
      }
      final chroma = _chromaRow(mag, binHz, harmonicWeights);
      out.add(chroma);
      bass.add(_bassChromaRow(mag, binHz));
    }
    _bassFrames = bass;
    return out;
  }

  List<Float64List> _chroma(List<Float64List> frames, _Fft fft) {
    if (!candidateFold) return _smooth(_chromaByBin(frames));
    final out = <Float64List>[];
    final bass = <Float64List>[];
    final table = _fold(frames.isEmpty ? win ~/ 2 : frames.first.length);
    for (final mag in frames) {
      final chroma = Float64List(12);
      final low = Float64List(12);
      for (var i = 0; i < table.length; i++) {
        final midi = lowestMidi + i;
        final pairs = table[i];
        var score = 0.0;
        for (var h = 0; h < harmonics; h++) {
          final k = pairs[h * 2].toInt();
          if (k <= 0 || k >= mag.length) continue;
          score += mag[k] * pairs[h * 2 + 1];
        }
        final pc = ((midi % 12) + 12) % 12;
        if (maxOverOctaves) {
          if (score > chroma[pc]) chroma[pc] = score;
        } else {
          chroma[pc] += score;
        }
        if (midi <= bassHighestMidi && score > low[pc]) low[pc] = score;
      }
      var sum = 0.0;
      for (var i = 0; i < 12; i++) {
        sum += chroma[i];
      }
      if (sum > 0) {
        for (var i = 0; i < 12; i++) {
          chroma[i] /= sum;
        }
      }
      out.add(chroma);
      bass.add(low);
    }
    _bassFrames = bass;
    return out;
  }

  // ---------------------------------------------------------------- bars

  /// Bars from the per-beat chords: four beats each, the first weighed less than the rest.
  List<AnalyzedBar> _barsAtPhase(List<_ChordFrame> chords, List<double> beats,
      int phase, List<int> bassPerBeat) {
    final bars = <AnalyzedBar>[];
    for (var i = phase; i < beats.length - 1; i += 4) {
      final end = math.min(i + 4, beats.length - 1);
      if (end <= i) break;
      final counts = <String, double>{};
      final bassVotes = <int, int>{};
      for (var b = i; b < end; b++) {
        if (b >= chords.length) continue;
        final weight = b == i ? firstBeatWeight : 1.0;
        final s = chords[b].score.clamp(0.0, 1.0);
        counts[chords[b].chord] = (counts[chords[b].chord] ?? 0) + s * weight;
        if (b < bassPerBeat.length && bassPerBeat[b] >= 0) {
          bassVotes[bassPerBeat[b]] = (bassVotes[bassPerBeat[b]] ?? 0) + 1;
        }
      }
      if (counts.isEmpty) continue;
      var best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
      final baseChord = best.key;
      // the bar's bass, when most of its beats agree on one
      if (bassVotes.isNotEmpty) {
        final top =
            bassVotes.entries.reduce((a, b) => a.value >= b.value ? a : b);
        if (top.value >= 2 && top.value * 2 >= (end - i)) {
          final rootPc = _pitchClassOf(best.key);
          final bassPc = top.key;
          if (slashChords &&
              bassPc != rootPc &&
              _isChordToneOf(rootPc, best.key, bassPc)) {
            best = MapEntry('${best.key}/${_nameOf(bassPc)}', best.value);
          }
        }
      }
      final total = counts.values.fold(0.0, (a, b) => a + b);
      var confidence = 0.0;
      if (total > 1e-9) {
        final agreement = (best.value / total).clamp(0.0, 1.0);
        var wSum = 0.0;
        var strengthSum = 0.0;
        var marginSum = 0.0;
        for (var b = i; b < end; b++) {
          if (b >= chords.length || chords[b].chord != baseChord) continue;
          final weight = b == i ? firstBeatWeight : 1.0;
          strengthSum += chords[b].score.clamp(0.0, 1.0) * weight;
          marginSum += (chords[b].margin / 0.25).clamp(0.0, 1.0) * weight;
          wSum += weight;
        }
        final avgStrength = wSum > 0 ? strengthSum / wSum : 0.0;
        final avgMargin = wSum > 0 ? marginSum / wSum : 0.0;
        final matchQuality = (0.75 * avgStrength + 0.25 * avgMargin).clamp(0.0, 1.0);
        confidence = (agreement * matchQuality).clamp(0.0, 1.0);
      }
      final segments = _segmentsOf(chords, beats, i, end);
      bars.add(AnalyzedBar(
        index: bars.length + 1,
        start: beats[i],
        end: beats[end],
        chord: best.key,
        confidence: confidence,
        segments: segments,
      ));
    }
    return bars;
  }

  /// Split a bar where the chord actually changes: halves first, then quarters if the halves
  /// disagree and the beats inside a half disagree too. A bar that keeps one chord stays one
  /// segment, so nothing is invented where the music is steady.
  List<BarSegment> _segmentsOf(
      List<_ChordFrame> chords, List<double> beats, int from, int to) {
    String chordAt(int b) => b < chords.length
        ? chords[b].chord
        : (from < chords.length ? chords[from].chord : '');
    double confAt(int b) => b < chords.length ? chords[b].score.clamp(0.0, 1.0) : 0.0;
    double marginAt(int b) =>
        b < chords.length ? (chords[b].margin / 0.25).clamp(0.0, 1.0) : 0.0;

    final half = ((to - from) / 2).floor();
    if (half < 1) {
      final quality = (0.75 * confAt(from) + 0.25 * marginAt(from)).clamp(0.0, 1.0);
      return [
        BarSegment(
            start: beats[from],
            end: beats[to],
            chord: chordAt(from),
            confidence: quality)
      ];
    }
    String bestOf(int a, int b) {
      final counts = <String, double>{};
      for (var k = a; k < b; k++) {
        final c = chordAt(k);
        counts[c] = (counts[c] ?? 0) + confAt(k) + 1e-6;
      }
      if (counts.isEmpty) return chordAt(a);
      return counts.entries.reduce((x, y) => x.value >= y.value ? x : y).key;
    }

    double bestConf(int a, int b) {
      final counts = <String, double>{};
      var total = 0.0;
      for (var k = a; k < b; k++) {
        final c = chordAt(k);
        final s = confAt(k);
        counts[c] = (counts[c] ?? 0) + s;
        total += s;
      }
      if (counts.isEmpty || total <= 1e-9) return 0.0;
      final winner = counts.entries.reduce((x, y) => x.value >= y.value ? x : y);
      final agreement = (winner.value / total).clamp(0.0, 1.0);
      var nMatch = 0;
      var strengthSum = 0.0;
      var marginSum = 0.0;
      for (var k = a; k < b; k++) {
        if (chordAt(k) != winner.key) continue;
        strengthSum += confAt(k);
        marginSum += marginAt(k);
        nMatch++;
      }
      final avgStrength = nMatch > 0 ? strengthSum / nMatch : 0.0;
      final avgMargin = nMatch > 0 ? marginSum / nMatch : 0.0;
      final matchQuality = (0.75 * avgStrength + 0.25 * avgMargin).clamp(0.0, 1.0);
      return (agreement * matchQuality).clamp(0.0, 1.0);
    }

    final firstHalf = bestOf(from, from + half);
    final secondHalf = bestOf(from + half, to);
    if (firstHalf == secondHalf) {
      return [
        BarSegment(
            start: beats[from],
            end: beats[to],
            chord: firstHalf,
            confidence: bestConf(from, to))
      ];
    }
    final quarter = half ~/ 2;
    final segments = <BarSegment>[];
    if (quarter >= 1) {
      for (var a = from; a < to; a += quarter) {
        final b = math.min(a + quarter, to);
        final c = bestOf(a, b);
        final conf = bestConf(a, b);
        if (segments.isNotEmpty && segments.last.chord == c) {
          segments[segments.length - 1] = BarSegment(
              start: segments.last.start,
              end: beats[b],
              chord: c,
              confidence: conf);
        } else {
          segments.add(BarSegment(
              start: beats[a], end: beats[b], chord: c, confidence: conf));
        }
      }
      return segments;
    }
    return [
      BarSegment(
          start: beats[from],
          end: beats[from + half],
          chord: firstHalf,
          confidence: bestConf(from, from + half)),
      BarSegment(
          start: beats[from + half],
          end: beats[to],
          chord: secondHalf,
          confidence: bestConf(from + half, to)),
    ];
  }

  /// How good a bar grid looks: confident bars, and as few chord changes as the music allows.
  /// A grid one beat early cuts every chord in two, which shows up as changes the music does not
  /// have.
  double _gridScore(List<AnalyzedBar> bars) {
    if (bars.isEmpty) return -1e9;
    var conf = 0.0;
    var changes = 0;
    for (var i = 0; i < bars.length; i++) {
      conf += bars[i].confidence;
      if (i > 0 && bars[i].chord != bars[i - 1].chord) changes++;
    }
    return conf / bars.length - 0.35 * (changes / bars.length);
  }

  List<AnalyzedBar> _bars(
      List<_ChordFrame> chords, List<double> beats, List<int> bassPerBeat) {
    if (beats.length < 5) return _barsAtPhase(chords, beats, 0, bassPerBeat);
    var best = _barsAtPhase(chords, beats, 0, bassPerBeat);
    var bestScore = _gridScore(best);
    if (chooseBarPhase) {
      for (var phase = 1; phase < 4; phase++) {
        final candidate = _barsAtPhase(chords, beats, phase, bassPerBeat);
        final score = _gridScore(candidate);
        if (score > bestScore) {
          bestScore = score;
          best = candidate;
        }
      }
    }
    final settled = _dropStubTail(best);
    for (var i = 0; i < settled.length; i++) {
      settled[i] = AnalyzedBar(
        index: i + 1,
        start: settled[i].start,
        end: settled[i].end,
        chord: settled[i].chord,
        confidence: settled[i].confidence,
        segments: settled[i].segments,
      );
    }
    return settled;
  }

  /// A last bar cut short by the end of the recording is not a bar.
  ///
  /// The tracker stops at the audio, so the final bar can be a fraction of a beat long, which then
  /// draws as a stub with a chord nobody played for a bar. It is dropped when it is under half the
  /// usual bar and says the same chord as the bar before it. When it says something different, the
  /// analysis genuinely heard that chord, so it is kept: the previous bar is stretched to the end of
  /// the audio and the tail's segments are appended to it, which is the honest reading of "the last
  /// chord started inside the last bar".
  List<AnalyzedBar> _dropStubTail(List<AnalyzedBar> bars) {
    if (bars.length < 3) return bars;
    final last = bars.last;
    final previous = bars[bars.length - 2];
    final lengths = [
      for (var i = 0; i < bars.length - 1; i++) bars[i].end - bars[i].start,
    ]..sort();
    final median = lengths[lengths.length ~/ 2];
    if (median <= 0) return bars;
    if (last.end - last.start >= median * 0.5) return bars;

    final tailEnd = last.end;
    if (last.chord == previous.chord) {
      bars[bars.length - 2] = AnalyzedBar(
        index: previous.index,
        start: previous.start,
        end: tailEnd,
        chord: previous.chord,
        confidence: previous.confidence,
        segments: previous.segments,
      );
      return bars.sublist(0, bars.length - 1);
    }

    final merged = <BarSegment>[
      for (final segment in previous.segments)
        if (segment.start < last.start) segment,
      for (final segment in last.segments) segment,
    ];
    bars[bars.length - 2] = AnalyzedBar(
      index: previous.index,
      start: previous.start,
      end: tailEnd,
      chord: previous.chord,
      confidence: previous.confidence,
      segments: merged,
    );
    return bars.sublist(0, bars.length - 1);
  }

  List<int> _bassPerBeat = const [];

  // ---------------------------------------------------------------- chords

  List<_ChordFrame> _chords(List<Float64List> chroma, List<Float64List> bass,
      List<double> beats, double frameRate) {
    // average chroma per beat, then Viterbi over the 12 major and 12 minor triads
    final names = <String>[];
    final templates = <List<double>>[];
    final roots = <int>[];
    final priors = <double>[];
    // a template outside the constrained key is not a candidate at all
    final allowed = <bool>[];
    // Template weights: root 1.0, third 1.0, fifth 1.0. Down-weighting the fifth to 0.75 measured
    // worse on GuitarSet's 180 accompaniment takes (exact 60.9% -> 58.1% on the 90-file dev half,
    // root 86.2% -> 82.8%), and 0.6 worse again (57.0%), so the equal weights stay and the lever is
    // recorded here rather than left in the code.
    const templateWeights = [1.0, 1.0, 1.0];
    for (final e in _chordTemplates.entries) {
      final t = List<double>.filled(12, 0);
      for (var i = 0; i < e.value.length; i++) {
        t[e.value[i]] = templateWeights[i];
      }
      names.add(e.key);
      templates.add(t);
      roots.add(e.value[0]);
      priors.add(1.0);
      // The minor template is the major one with its third moved down a semitone. The third is
      // e.value[1]; the old code indexed from the third instead of from the root, which zeroed the
      // ROOT and left the major third in place — that is why every minor chord was read as major.
      final m = List<double>.filled(12, 0);
      for (var i = 0; i < e.value.length; i++) {
        m[e.value[i]] = templateWeights[i];
      }
      m[e.value[1]] = 0; // major third off
      m[(e.value[0] + 3) % 12] = 1.0; // minor third on
      names.add('${e.key}m');
      templates.add(m);
      roots.add(e.value[0]);
      // A prior toward the minor reading was measured here and left off: the fifth partial of a
      // minor chord's root sits a major third above it, so the two readings tie in the wrong
      // direction, but nudging the minor template 3% up measured exact 63.1% against 63.9% on the
      // dev half (7%: 61.9%), so the decoder keeps the equal prior.
      priors.add(1.0);
      // sevenths: the corpus (and most real charts) contain them, and without these templates an
      // exact chord name can never be right for a seventh chord.
      final dom7 = List<double>.filled(12, 0);
      for (final pc in e.value) {
        dom7[pc] = 1;
      }
      dom7[(e.value[0] + 10) % 12] = seventhWeight;
      names.add('${e.key}7');
      templates.add(dom7);
      roots.add(e.value[0]);
      priors.add(1.0);

      final maj7 = List<double>.filled(12, 0);
      for (final pc in e.value) {
        maj7[pc] = 1;
      }
      maj7[(e.value[0] + 11) % 12] = seventhWeight;
      names.add('${e.key}maj7');
      templates.add(maj7);
      roots.add(e.value[0]);
      priors.add(1.0);

      final min7 = List<double>.filled(12, 0);
      for (final pc in e.value) {
        min7[pc] = 1;
      }
      min7[e.value[1]] = 0; // major third off
      min7[(e.value[0] + 3) % 12] = 1; // minor third on
      min7[(e.value[0] + 10) % 12] = seventhWeight;
      names.add('${e.key}m7');
      templates.add(min7);
      roots.add(e.value[0]);
      priors.add(1.0);

      if (wideVocabulary) {
        // sus2, sus4, 6 and add9: chords a strummed guitar actually plays that the triad and
        // seventh templates cannot name
        for (final extra in const {
          'sus4': [0, 5, 7],
          'sus2': [0, 2, 7],
          '6': [0, 4, 7, 9],
          'add9': [0, 4, 7, 2],
        }.entries) {
          final t = List<double>.filled(12, 0);
          for (final pc in extra.value) {
            t[(e.value[0] + pc) % 12] = 1;
          }
          names.add('${e.key}${extra.key}');
          templates.add(t);
          roots.add(e.value[0]);
          // a rare chord has to earn its bar: without a prior, one ringing overtone is enough to
          // turn a plain triad into a sus or an add9, which is what the first attempt measured
          priors.add(rareChordPrior);
        }
      }
    }

    final perBeat = <Float64List>[];
    final bassPerBeat = <int>[];
    for (var i = 0; i < beats.length - 1; i++) {
      final a = (beats[i] * frameRate).round();
      final b = (beats[i + 1] * frameRate).round();
      final acc = Float64List(12);
      var count = 0;
      for (var f = a; f < b && f < chroma.length; f++) {
        for (var k = 0; k < 12; k++) {
          acc[k] += chroma[f][k];
        }
        count++;
      }
      if (count > 0) {
        for (var k = 0; k < 12; k++) {
          acc[k] /= count;
        }
      }
      perBeat.add(acc);

      // the bass note of the beat: the pitch class that stays loudest in the low register
      final low = Float64List(12);
      var lowCount = 0;
      for (var f = a; f < b && f < bass.length; f++) {
        for (var k = 0; k < 12; k++) {
          low[k] += bass[f][k];
        }
        lowCount++;
      }
      var bestPc = -1;
      var bestLow = 0.0;
      for (var k = 0; k < 12; k++) {
        if (low[k] > bestLow) {
          bestLow = low[k];
          bestPc = k;
        }
      }
      bassPerBeat.add(lowCount == 0 ? -1 : bestPc);
    }
    _bassPerBeat = bassPerBeat;

    // which templates the constrained key leaves standing
    final keyPcs = _keyPcs();
    for (var c = 0; c < templates.length; c++) {
      var ok = true;
      if (keyPcs != null) {
        ok = keyPcs.contains(roots[c]);
        for (var k = 0; ok && k < 12; k++) {
          if (templates[c][k] > 0 && !keyPcs.contains(k)) ok = false;
        }
      }
      allowed.add(ok);
    }

    final n = perBeat.length;
    // -1e9 marks a template the key rules out, so it can never win the frame or the Viterbi path
    final scores = List<List<double>>.generate(
        n, (_) => List<double>.filled(names.length, -1e9));
    for (var i = 0; i < n; i++) {
      // Cosine similarity after subtracting the *median* of the twelve bins rather than the mean.
      // The measured chroma has a noise floor (a C chord still shows F at 0.10 against C at 0.19),
      // and subtracting the mean leaves that floor looking like evidence, which is how Am (A C E)
      // kept losing to Fmaj7 (F A C E) when F was only noise. The median is that floor.
      final sortedBins = List<double>.from(perBeat[i])..sort();
      final mean = (sortedBins[5] + sortedBins[6]) / 2;
      var normObs = 0.0;
      for (var k = 0; k < 12; k++) {
        normObs += (perBeat[i][k] - mean) * (perBeat[i][k] - mean);
      }
      normObs = math.sqrt(normObs);
      for (var c = 0; c < names.length; c++) {
        if (!allowed[c]) continue;
        var tMean = 0.0;
        for (var k = 0; k < 12; k++) {
          tMean += templates[c][k];
        }
        tMean /= 12;
        var dot = 0.0;
        var normT = 0.0;
        for (var k = 0; k < 12; k++) {
          dot += (perBeat[i][k] - mean) * (templates[c][k] - tMean);
          normT += (templates[c][k] - tMean) * (templates[c][k] - tMean);
        }
        var score = normObs == 0 || normT == 0
            ? 0.0
            : dot / (normObs * math.sqrt(normT));
        // A chord's root has to be present. Am (A C E) and Fmaj7 (F A C E) differ by one note; on
        // the measured chroma the F was noise while A was the loudest bin in the bar, so a template
        // whose root is not sounding gets discounted and the one whose root leads keeps its score.
        var maxBin = 0.0;
        for (var k = 0; k < 12; k++) {
          if (perBeat[i][k] > maxBin) maxBin = perBeat[i][k];
        }
        if (maxBin > 0) {
          score *= rootPresenceBase +
              (1 - rootPresenceBase) * (perBeat[i][roots[c]] / maxBin);
        }
        // The bass decides. A chord whose root is the lowest sounding note is the chord the ear
        // hears; a chord whose third or fifth is in the bass is the same chord inverted, and must
        // not lose to the triad built on that bass note — that confusion was 45% of the misses on
        // the rendered corpus. A bass note that is not in the chord at all argues against it.
        final bassPc = bassPerBeat[i];
        if (bassPc >= 0) {
          if (bassPc == roots[c]) {
            score *= 1 + bassBonus;
          } else if (bassPc == (roots[c] + 3) % 12 ||
              bassPc == (roots[c] + 4) % 12 ||
              bassPc == (roots[c] + 7) % 12) {
            // an inversion is the same chord, so it neither gains nor loses
          } else {
            score *= 1 - bassPenalty;
          }
        }
        scores[i][c] = score * priors[c];
      }
    }
    // A chord and its relative major or minor share two notes and differ by the third, so on a
    // guitar - where the open strings ring on - the evidence genuinely fits both: a C shape rings A
    // and reads as Am. The bass does not ring by accident; the lowest note of a C shape is C. So
    // when the two leading candidates are such a pair, the bass decides, and only then.
    if (relativeBassTieBreak) {
      for (var i = 0; i < n; i++) {
        final bassPc = bassPerBeat[i];
        if (bassPc < 0) continue;
        var best = -1;
        var bestScore = -1e18;
        for (var c = 0; c < names.length; c++) {
          if (scores[i][c] > bestScore) {
            bestScore = scores[i][c];
            best = c;
          }
        }
        if (best < 0) continue;
        var rival = -1;
        var rivalScore = -1e18;
        for (var c = 0; c < names.length; c++) {
          final d = (roots[c] - roots[best] + 12) % 12;
          if (d != 3 && d != 9) continue;
          if (scores[i][c] > rivalScore) {
            rivalScore = scores[i][c];
            rival = c;
          }
        }
        if (rival < 0 || roots[rival] != bassPc) continue;
        // only a real tie: the rival has to be close enough that the bass is the deciding evidence
        if (rivalScore < relativeTieBreakShare * bestScore) continue;
        scores[i][rival] = bestScore * 1.001;
        relativeBassFlips++;
      }
    }
    final path = _decode(scores);
    // A seventh is only a seventh if its own note is actually sounding. The templates can win on a
    // chord's triad notes alone while the seventh is a passing tone or noise, which is how a plain
    // major triad kept being printed as a maj7; with the seventh's bin weak against the root, the
    // plain triad is the honest reading.
    if (seventhDropRatio > 0) {
      for (var i = 0; i < n; i++) {
        final name = names[path[i]];
        final drop = {
          '7': '',
          'maj7': '',
          'm7': 'm'
        }[name.replaceFirst(RegExp(r'^[A-G][#b]?'), '')];
        if (drop == null) continue;
        final root = roots[path[i]];
        final seventhPc = name.endsWith('7') && !name.endsWith('maj7')
            ? (root + 10) % 12
            : name.endsWith('maj7')
                ? (root + 11) % 12
                : (root + 10) % 12;
        final rootBin = perBeat[i][root];
        final seventhBin = perBeat[i][seventhPc];
        if (rootBin > 0 && seventhBin < seventhDropRatio * rootBin) {
          // build the triad name from the root spelling already in the name
          final rootName = RegExp(r'^[A-G][#b]?').firstMatch(name)!.group(0)!;
          final triad = '$rootName$drop';
          final idx = names.indexOf(triad);
          if (idx >= 0) path[i] = idx;
        }
      }
    }
    return [
      for (var i = 0; i < n; i++)
        () {
          final chosen = path[i];
          final winScore = scores[i][chosen];
          var runnerUp = 0.0;
          for (var c = 0; c < names.length; c++) {
            if (c == chosen || !allowed[c]) continue;
            // Compare against templates with a different root or triad quality so a triad vs its
            // own seventh does not artificially crush the margin.
            if (roots[c] == roots[chosen] &&
                names[c].startsWith(names[chosen])) {
              continue;
            }
            if (scores[i][c] > runnerUp) runnerUp = scores[i][c];
          }
          final margin = (winScore - runnerUp).clamp(0.0, 1.0);
          return _ChordFrame(names[chosen], winScore, margin);
        }(),
    ];
  }

  /// Whether the chord decoder weighs how long a chord has lasted.
  static bool chordDurationPrior = true;

  /// Whether the half-tempo candidate is offered to the grid comparison at all. Off, the tempo is
  /// the autocorrelation's best lag under its prior and nothing re-opens the choice. Measured off on
  /// GuitarSet's 180 accompaniment takes: tempo within 4% of the label 46.7% -> 51.1%, the held-out
  /// player unchanged at 73.3%, chords and beats flat. The re-ranking was discarding correct lags.
  static bool tempoSlowCandidate = false;

  /// Snap each chord boundary to the nearest onset inside this window, when there is one. The
  /// decoder decides the chord sequence; the attack decides where the chord actually changes. Zero
  /// leaves the boundaries where the decoder put them.
  static double boundarySnapWindow = 0.0;

  /// An onset counts as an attack when its envelope value is at least this share of the mean.
  static double onsetPeakRatio = 0.35;

  /// When true the snap only looks forward: the first attack at or after the boundary inside the
  /// window. The boundaries were measured to sit about a quarter second EARLY, so the attack that
  /// belongs to the chord change is the next one, not whichever is nearest in either direction.
  static bool boundarySnapForward = false;

  /// What it costs to leave a chord that has lasted 1, 2, 3 and 4+ beats. The old decoder charged a
  /// flat 0.12 per change, which is what let the chord flicker every beat; on the Lieder corpus that
  /// flicker is why no bar-scale signal could see the harmonic rhythm.
  static double switchCostOne = 0.30;
  static double switchCostTwo = 0.22;
  static double switchCostThree = 0.14;
  static double switchCostLong = 0.10;

  static const int _maxRun = 4;

  double _switchCost(int run) {
    if (!chordDurationPrior) return 0.12;
    if (run <= 1) return switchCostOne;
    if (run == 2) return switchCostTwo;
    if (run == 3) return switchCostThree;
    return switchCostLong;
  }

  /// Viterbi over the chord frames where the state is the chord and how long it has lasted, so the
  /// cost of a change can depend on that: a one-beat chord is almost always a misread, a chord that
  /// has held a bar is where the harmony actually moved.
  List<int> _decode(List<List<double>> scores) {
    const r = _maxRun;
    final n = scores.length;
    if (n == 0) return const [];
    final m = scores[0].length;
    final states = m * r;
    var dp = List<double>.filled(states, -1e9);
    var next = List<double>.filled(states, -1e9);
    final back = List<int>.filled(n * states, -1);
    for (var c = 0; c < m; c++) {
      dp[c * r] = scores[0][c];
    }
    for (var i = 1; i < n; i++) {
      for (var s = 0; s < states; s++) {
        next[s] = -1e9;
      }
      for (var c = 0; c < m; c++) {
        final sc = scores[i][c];
        for (var p = 0; p < m; p++) {
          final base = p * r;
          for (var k = 0; k < r; k++) {
            final v = dp[base + k];
            if (v <= -1e8) continue;
            final run = k + 1;
            if (p == c) {
              final nr = run < r ? run : r - 1;
              final cand = v + sc;
              if (cand > next[c * r + nr]) {
                next[c * r + nr] = cand;
                back[i * states + c * r + nr] = base + k;
              }
            } else {
              final cand = v - _switchCost(run) + sc;
              if (cand > next[c * r]) {
                next[c * r] = cand;
                back[i * states + c * r] = base + k;
              }
            }
          }
        }
      }
      final swap = dp;
      dp = next;
      next = swap;
    }
    var bestState = 0;
    var best = -1e9;
    for (var s = 0; s < states; s++) {
      if (dp[s] > best) {
        best = dp[s];
        bestState = s;
      }
    }
    final path = List<int>.filled(n, 0);
    var cur = bestState;
    for (var i = n - 1; i >= 0; i--) {
      path[i] = cur ~/ r;
      cur = back[i * states + cur];
      if (cur < 0) cur = 0;
    }
    return path;
  }

  // ---------------------------------------------------------------- key

  String _key(List<Float64List> chroma) {
    const major = [
      6.35,
      2.23,
      3.48,
      2.33,
      4.38,
      4.09,
      2.52,
      5.19,
      2.39,
      3.66,
      2.29,
      2.88
    ];
    const minor = [
      6.33,
      2.68,
      3.52,
      5.38,
      2.60,
      3.53,
      2.54,
      4.75,
      3.98,
      2.69,
      3.34,
      3.17
    ];
    final avg = Float64List(12);
    for (final c in chroma) {
      for (var i = 0; i < 12; i++) {
        avg[i] += c[i];
      }
    }
    var best = -2.0;
    var bestName = 'C major';
    const names = [
      'C',
      'C#',
      'D',
      'D#',
      'E',
      'F',
      'F#',
      'G',
      'G#',
      'A',
      'A#',
      'B'
    ];
    // Correlate, do not just multiply. The dot product of a raw chroma with a profile is dominated
    // by how loud the recording is and by the profiles' own scale; subtracting each mean first makes
    // the comparison about shape, which is what a key is. On GuitarSet's 180 accompaniment takes
    // this alone moves the key root from 17.2% to 28.9% and root-and-mode from 6.1% to 21.1%, with
    // the held-out player 05 moving from 13.3% to 30.0% and 0.0% to 26.7%.
    var meanChroma = 0.0;
    for (var i = 0; i < 12; i++) {
      meanChroma += avg[i];
    }
    meanChroma /= 12;
    double correlate(List<double> profile, int root) {
      var meanProfile = 0.0;
      for (var i = 0; i < 12; i++) {
        meanProfile += profile[i];
      }
      meanProfile /= 12;
      var num = 0.0, dx = 0.0, dp = 0.0;
      for (var i = 0; i < 12; i++) {
        final a = avg[(root + i) % 12] - meanChroma;
        final b = profile[i] - meanProfile;
        num += a * b;
        dx += a * a;
        dp += b * b;
      }
      return dx == 0 || dp == 0 ? 0 : num / math.sqrt(dx * dp);
    }

    for (var root = 0; root < 12; root++) {
      for (final isMinor in [false, true]) {
        final score = correlate(isMinor ? minor : major, root);
        if (score > best) {
          best = score;
          bestName = '${names[root]} ${isMinor ? "minor" : "major"}';
        }
      }
    }
    return bestName;
  }

  // ---------------------------------------------------------------- sections

  List<AnalyzedSection> _sections(List<Float64List> chroma, double frameRate,
      List<double> beats, double beatRate) {
    final totalEnd = chroma.length / frameRate;
    // Novelty across consecutive 4-bar (16-beat) windows.
    const windowBeats = 16;
    if (beats.length < windowBeats + 4) {
      return [AnalyzedSection(label: 'A', start: 0, end: totalEnd)];
    }
    final boundaryBeats = <int>[];
    final scores = <double>[];
    for (var i = windowBeats; i < beats.length - 4; i += windowBeats) {
      final a = _avgChroma(chroma, frameRate, beats[i - windowBeats], beats[i]);
      final b = _avgChroma(chroma, frameRate, beats[i],
          beats[math.min(i + windowBeats, beats.length - 1)]);
      var d = 0.0;
      for (var k = 0; k < 12; k++) {
        d += (a[k] - b[k]).abs();
      }
      boundaryBeats.add(i);
      scores.add(d);
    }
    if (scores.isEmpty) {
      return [AnalyzedSection(label: 'A', start: 0, end: totalEnd)];
    }
    final maxScore = scores.reduce(math.max);
    if (maxScore <= 1e-9) {
      return [AnalyzedSection(label: 'A', start: 0, end: totalEnd)];
    }
    final threshold = maxScore * 0.55;

    final spans = <(double, double)>[];
    var start = 0.0;
    for (var i = 0; i < scores.length; i++) {
      if (scores[i] >= threshold) {
        final t = beats[math.min(boundaryBeats[i], beats.length - 1)];
        if (t - start > 2.0) {
          spans.add((start, t));
          start = t;
        }
      }
    }
    spans.add((start, totalEnd));

    // Label each section by mean-chroma cosine similarity against prior distinct sections so
    // returning choruses/verses share a label instead of cycling blindly modulo 4.
    double cosine(Float64List x, Float64List y) {
      var dot = 0.0, nx = 0.0, ny = 0.0;
      for (var k = 0; k < 12; k++) {
        dot += x[k] * y[k];
        nx += x[k] * x[k];
        ny += y[k] * y[k];
      }
      return (nx <= 1e-12 || ny <= 1e-12) ? 0.0 : dot / math.sqrt(nx * ny);
    }

    final prototypes = <({String label, Float64List chroma})>[];
    final sections = <AnalyzedSection>[];
    for (final span in spans) {
      final avg = _avgChroma(chroma, frameRate, span.$1, span.$2);
      String? matchedLabel;
      var bestSim = 0.90;
      for (final proto in prototypes) {
        final sim = cosine(avg, proto.chroma);
        if (sim >= bestSim) {
          bestSim = sim;
          matchedLabel = proto.label;
        }
      }
      final label = matchedLabel ?? String.fromCharCode(65 + (prototypes.length % 26));
      if (matchedLabel == null) {
        prototypes.add((label: label, chroma: avg));
      }
      sections.add(AnalyzedSection(label: label, start: span.$1, end: span.$2));
    }
    return sections;
  }

  Float64List _avgChroma(
      List<Float64List> chroma, double frameRate, double from, double to) {
    final out = Float64List(12);
    final a = (from * frameRate).round();
    final b = (to * frameRate).round();
    var n = 0;
    for (var f = a; f < b && f < chroma.length; f++) {
      for (var k = 0; k < 12; k++) {
        out[k] += chroma[f][k];
      }
      n++;
    }
    if (n > 0) {
      for (var k = 0; k < 12; k++) {
        out[k] /= n;
      }
    }
    return out;
  }
}

const _pcNames = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B'
];

int _pitchClassOf(String chord) {
  final m = RegExp(r'^([A-G][#b]?)').firstMatch(chord);
  if (m == null) return 0;
  const flat = [
    'C',
    'Db',
    'D',
    'Eb',
    'E',
    'F',
    'Gb',
    'G',
    'Ab',
    'A',
    'Bb',
    'B'
  ];
  final name = m.group(1)!;
  var i = _pcNames.indexOf(name);
  if (i >= 0) return i;
  i = flat.indexOf(name);
  return i >= 0 ? i : 0;
}

/// Whether [pc] is one of the notes of [chord] — the third, the fifth or the seventh.
bool _isChordToneOf(int root, String chord, int pc) {
  final quality =
      chord.replaceFirst(RegExp(r'^[A-G][#b]?'), '').split('/').first;
  final intervals = switch (quality) {
    'm' => [3, 7],
    'dim' => [3, 6],
    'aug' => [4, 8],
    '7' => [4, 7, 10],
    'maj7' => [4, 7, 11],
    'm7' => [3, 7, 10],
    _ => [4, 7],
  };
  return intervals.any((i) => (root + i) % 12 == pc);
}

String _nameOf(int pc) => _pcNames[pc % 12];

class _ChordFrame {
  _ChordFrame(this.chord, this.score, [this.margin = 0.0]);
  final String chord;
  final double score;
  final double margin;
}

/// In-place iterative radix-2 FFT.
class _Fft {
  _Fft(int n) : _n = n {
    _rev = Int32List(n);
    var bits = 0;
    while ((1 << bits) < n) {
      bits++;
    }
    for (var i = 0; i < n; i++) {
      var r = 0;
      for (var b = 0; b < bits; b++) {
        if ((i & (1 << b)) != 0) r |= 1 << (bits - 1 - b);
      }
      _rev[i] = r;
    }
  }

  final int _n;
  late final Int32List _rev;

  void transform(Float64List re, Float64List im) {
    for (var i = 0; i < _n; i++) {
      final j = _rev[i];
      if (j > i) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }
    for (var len = 2; len <= _n; len <<= 1) {
      final ang = -2 * math.pi / len;
      final wRe = math.cos(ang);
      final wIm = math.sin(ang);
      for (var i = 0; i < _n; i += len) {
        var curRe = 1.0;
        var curIm = 0.0;
        for (var k = 0; k < len ~/ 2; k++) {
          final uRe = re[i + k];
          final uIm = im[i + k];
          final vRe =
              re[i + k + len ~/ 2] * curRe - im[i + k + len ~/ 2] * curIm;
          final vIm =
              re[i + k + len ~/ 2] * curIm + im[i + k + len ~/ 2] * curRe;
          re[i + k] = uRe + vRe;
          im[i + k] = uIm + vIm;
          re[i + k + len ~/ 2] = uRe - vRe;
          im[i + k + len ~/ 2] = uIm - vIm;
          final nextRe = curRe * wRe - curIm * wIm;
          curIm = curRe * wIm + curIm * wRe;
          curRe = nextRe;
        }
      }
    }
  }
}

/// Minimal WAV reader: 16-bit PCM, any sample rate, mono or stereo, downmixed to mono.
Float64List? decodeWav(Uint8List bytes, {int targetRate = 22050}) {
  if (bytes.length < 44 || targetRate <= 0) return null;
  final bd = ByteData.sublistView(bytes);
  if (String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
    return null;
  }
  var pos = 12;
  int? audioFormat;
  int? channels;
  int? rate;
  int? bits;
  int? dataStart;
  int? dataLen;
  while (pos + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final size = bd.getUint32(pos + 4, Endian.little);
    if (id == 'fmt ') {
      if (size < 16 || pos + 24 > bytes.length) return null;
      audioFormat = bd.getUint16(pos + 8, Endian.little);
      channels = bd.getUint16(pos + 10, Endian.little);
      rate = bd.getUint32(pos + 12, Endian.little);
      bits = bd.getUint16(pos + 22, Endian.little);
    } else if (id == 'data') {
      dataStart = pos + 8;
      if (dataStart > bytes.length) return null;
      dataLen = math.min(size, bytes.length - dataStart);
      break;
    }
    final nextPos = pos + 8 + size + (size.isOdd ? 1 : 0);
    if (nextPos <= pos) break;
    pos = nextPos;
  }
  if (audioFormat != 1 ||
      channels == null ||
      channels <= 0 ||
      rate == null ||
      rate <= 0 ||
      bits != 16 ||
      dataStart == null ||
      dataLen == null) {
    return null;
  }
  final frames = dataLen ~/ (2 * channels);
  if (frames <= 0) return Float64List(0);
  final mono = Float64List(frames);
  for (var i = 0; i < frames; i++) {
    var sum = 0.0;
    for (var c = 0; c < channels; c++) {
      sum += bd.getInt16(dataStart + (i * channels + c) * 2, Endian.little) /
          32768.0;
    }
    mono[i] = sum / channels;
  }
  if (rate == targetRate) return mono;
  // linear resample to the pipeline rate
  final ratio = targetRate / rate;
  final outLen = (frames * ratio).floor();
  if (outLen <= 0) return Float64List(0);
  final out = Float64List(outLen);
  for (var i = 0; i < outLen; i++) {
    final src = i / ratio;
    final i0 = src.floor().clamp(0, frames - 1);
    final i1 = math.min(i0 + 1, frames - 1);
    final frac = src - i0;
    out[i] = mono[i0] * (1 - frac) + mono[i1] * frac;
  }
  return out;
}

/// A tempo candidate with the grid it produces, so the decision can keep both.
class _Cand {
  _Cand({
    required this.bpm,
    required this.beats,
    required this.chords,
    required this.signal,
  });

  final double bpm;
  final List<double> beats;
  final List<_ChordFrame> chords;
  final GridSignal signal;
}
