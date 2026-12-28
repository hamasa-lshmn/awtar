part of '../pipeline.dart';

extension AnalyzerKeySectionStage on Analyzer {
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
