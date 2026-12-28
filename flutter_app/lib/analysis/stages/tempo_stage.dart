part of '../pipeline.dart';

extension AnalyzerTempoStage on Analyzer {
  // ---------------------------------------------------------------- tempo

  /// The tempo, as the autocorrelation sees it, plus the half-tempo candidate when the slower pulse
  /// is also periodic. The decision between the two is made later, against where the chords change:
  /// periodicity alone cannot tell a slow bar from two fast ones.
  List<double> _tempoCandidates(List<double> onsets, double frameRate) {
    final minLag = (frameRate * 60 / Analyzer.maxBpm).floor();
    final maxLag = (frameRate * 60 / Analyzer.minBpm).ceil();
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
          math.exp(-0.5 * math.pow(math.log(bpm / Analyzer.tempoPriorCentre) / Analyzer.tempoPriorSigma, 2).toDouble());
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
          math.exp(-0.5 * math.pow(math.log(bpm / Analyzer.tempoPriorCentre) / Analyzer.tempoPriorSigma, 2).toDouble());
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
    if (Analyzer.tempoSlowCandidate && slowLag <= maxLag) {
      var slow = 0.0;
      var fast = 0.0;
      for (var i = 0; i + slowLag < onsets.length; i++) {
        slow += onsets[i] * onsets[i + slowLag];
      }
      for (var i = 0; i + bestLag < onsets.length; i++) {
        fast += onsets[i] * onsets[i + bestLag];
      }
      // only a candidate: the slower pulse has to be periodic too, and it still has to earn the beat
      if (fast > 0 && slow / fast >= Analyzer.halfTempoRatio) {
        out.add(60 * frameRate / slowLag);
      }
    }
    return out;
  }

  /// The signals for every tempo candidate, for measurement. Production uses [_weigh] on the same
  /// computation, so what the harness prints is what the analyser decides on.
  List<GridSignal> gridSignals(Float64List pcm) {
    final fft = RealFft(win);
    final frames = _spectra(pcm, fft);
    if (frames.isEmpty) return const [];
    final frameRate = sampleRate / hop;
    final onsets = _onsetEnvelope(frames);
    final chroma = _chroma(frames, fft);
    return [for (final c in _weigh(onsets, chroma, frameRate)) c.signal];
  }

  List<TempoCandidate> _weigh(
      List<double> onsets, List<Float64List> chroma, double frameRate) {
    final out = <TempoCandidate>[];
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

      out.add(TempoCandidate(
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
}
