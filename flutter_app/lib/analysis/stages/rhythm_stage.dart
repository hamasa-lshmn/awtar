part of '../pipeline.dart';

extension AnalyzerRhythmStage on Analyzer {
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
    final fft = RealFft(win);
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
        final short = (cur.end - cur.start) < Analyzer.flickerBeats * beatSeconds;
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
    final floor = Analyzer.onsetPeakRatio * sum / onsets.length;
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
      if (Analyzer.boundarySnapForward) {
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

  double _gridFit(List<ChordFrame> chords, List<double> beats) {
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

}
