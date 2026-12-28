part of '../pipeline.dart';

extension AnalyzerChromaStage on Analyzer {

  /// For each candidate note: the (bin, weight) pairs of its first Analyzer.harmonics.
  List<Float64List> _fold(int bins) {
    if (_foldTable != null && _foldWin == win && _foldVersion == Analyzer._tuningVersion) {
      return _foldTable!;
    }
    _foldVersion = Analyzer._tuningVersion;
    final binHz = sampleRate / win;
    final table = <Float64List>[];
    for (var midi = Analyzer.lowestMidi; midi <= Analyzer.highestMidi; midi++) {
      final pairs = Float64List(Analyzer.harmonics * 2);
      for (var h = 1; h <= Analyzer.harmonics; h++) {
        final hz = 440.0 * math.pow(2, (midi - 69) / 12.0) * h;
        final k = (hz / binHz).round();
        pairs[(h - 1) * 2] = k.toDouble();
        pairs[(h - 1) * 2 + 1] =
            math.pow(Analyzer.harmonicDecay, h - 1).toDouble() * (k < bins ? 1.0 : 0.0);
      }
      table.add(pairs);
    }
    _foldTable = table;
    _foldWin = win;
    return table;
  }

  List<Float64List> bassFrames(Float64List pcm) {
    final fft = RealFft(win);
    _chroma(_spectra(pcm, fft), fft);
    return _bassFrames;
  }

  /// The first chroma: every bin credited to the fundamentals it could belong to. Kept so the
  /// measurement harness can compare the two on the same audio; [Analyzer.candidateFold] picks which runs.
  /// The chroma averaged with its neighbours: the same smearing a longer window would give, at the
  /// cost of a few adds per frame instead of a longer FFT.
  List<Float64List> _smooth(List<Float64List> chroma) {
    if (Analyzer.chromaSmooth <= 0 || chroma.length < 3) return chroma;
    final k = Analyzer.chromaSmooth;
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

  /// One frame's bass-register chroma: FFT bins up to [Analyzer.bassHighestMidi] (~196 Hz for G3),
  /// normalized across the twelve pitch classes.
  Float64List _bassChromaRow(Float64List mag, double binHz) {
    final low = Float64List(12);
    final maxHz = 440.0 * math.pow(2, (Analyzer.bassHighestMidi - 69) / 12.0).toDouble();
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
    if (Analyzer.chromaEnergyGate > 0 && frames.isNotEmpty) {
      final energies = <double>[];
      for (final mag in frames) {
        var e = 0.0;
        for (var k = 1; k < mag.length; k++) {
          e += mag[k];
        }
        energies.add(e);
      }
      final sorted = [...energies]..sort();
      energyFloor = Analyzer.chromaEnergyGate * sorted[sorted.length ~/ 2];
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

  List<Float64List> _chroma(List<Float64List> frames, RealFft fft) {
    if (!Analyzer.candidateFold) return _smooth(_chromaByBin(frames));
    final out = <Float64List>[];
    final bass = <Float64List>[];
    final table = _fold(frames.isEmpty ? win ~/ 2 : frames.first.length);
    for (final mag in frames) {
      final chroma = Float64List(12);
      final low = Float64List(12);
      for (var i = 0; i < table.length; i++) {
        final midi = Analyzer.lowestMidi + i;
        final pairs = table[i];
        var score = 0.0;
        for (var h = 0; h < Analyzer.harmonics; h++) {
          final k = pairs[h * 2].toInt();
          if (k <= 0 || k >= mag.length) continue;
          score += mag[k] * pairs[h * 2 + 1];
        }
        final pc = ((midi % 12) + 12) % 12;
        if (Analyzer.maxOverOctaves) {
          if (score > chroma[pc]) chroma[pc] = score;
        } else {
          chroma[pc] += score;
        }
        if (midi <= Analyzer.bassHighestMidi && score > low[pc]) low[pc] = score;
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

}
