part of '../pipeline.dart';

extension AnalyzerChordStage on Analyzer {
  // ---------------------------------------------------------------- chords

  List<ChordFrame> _chords(List<Float64List> chroma, List<Float64List> bass,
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
    for (final e in Analyzer._chordTemplates.entries) {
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
      dom7[(e.value[0] + 10) % 12] = Analyzer.seventhWeight;
      names.add('${e.key}7');
      templates.add(dom7);
      roots.add(e.value[0]);
      priors.add(1.0);

      final maj7 = List<double>.filled(12, 0);
      for (final pc in e.value) {
        maj7[pc] = 1;
      }
      maj7[(e.value[0] + 11) % 12] = Analyzer.seventhWeight;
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
      min7[(e.value[0] + 10) % 12] = Analyzer.seventhWeight;
      names.add('${e.key}m7');
      templates.add(min7);
      roots.add(e.value[0]);
      priors.add(1.0);

      if (Analyzer.wideVocabulary) {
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
          priors.add(Analyzer.rareChordPrior);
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
    final keyPcs = Analyzer._keyPcs();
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
          score *= Analyzer.rootPresenceBase +
              (1 - Analyzer.rootPresenceBase) * (perBeat[i][roots[c]] / maxBin);
        }
        // The bass decides. A chord whose root is the lowest sounding note is the chord the ear
        // hears; a chord whose third or fifth is in the bass is the same chord inverted, and must
        // not lose to the triad built on that bass note — that confusion was 45% of the misses on
        // the rendered corpus. A bass note that is not in the chord at all argues against it.
        final bassPc = bassPerBeat[i];
        if (bassPc >= 0) {
          if (bassPc == roots[c]) {
            score *= 1 + Analyzer.bassBonus;
          } else if (bassPc == (roots[c] + 3) % 12 ||
              bassPc == (roots[c] + 4) % 12 ||
              bassPc == (roots[c] + 7) % 12) {
            // an inversion is the same chord, so it neither gains nor loses
          } else {
            score *= 1 - Analyzer.bassPenalty;
          }
        }
        scores[i][c] = score * priors[c];
      }
    }
    // A chord and its relative major or minor share two notes and differ by the third, so on a
    // guitar - where the open strings ring on - the evidence genuinely fits both: a C shape rings A
    // and reads as Am. The bass does not ring by accident; the lowest note of a C shape is C. So
    // when the two leading candidates are such a pair, the bass decides, and only then.
    if (Analyzer.relativeBassTieBreak) {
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
        if (rivalScore < Analyzer.relativeTieBreakShare * bestScore) continue;
        scores[i][rival] = bestScore * 1.001;
        Analyzer.relativeBassFlips++;
      }
    }
    final path = _decode(scores);
    // A seventh is only a seventh if its own note is actually sounding. The templates can win on a
    // chord's triad notes alone while the seventh is a passing tone or noise, which is how a plain
    // major triad kept being printed as a maj7; with the seventh's bin weak against the root, the
    // plain triad is the honest reading.
    if (Analyzer.seventhDropRatio > 0) {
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
        if (rootBin > 0 && seventhBin < Analyzer.seventhDropRatio * rootBin) {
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
          return ChordFrame(names[chosen], winScore, margin);
        }(),
    ];
  }

  double _switchCost(int run) {
    if (!Analyzer.chordDurationPrior) return 0.12;
    if (run <= 1) return Analyzer.switchCostOne;
    if (run == 2) return Analyzer.switchCostTwo;
    if (run == 3) return Analyzer.switchCostThree;
    return Analyzer.switchCostLong;
  }

  /// Viterbi over the chord frames where the state is the chord and how long it has lasted, so the
  /// cost of a change can depend on that: a one-beat chord is almost always a misread, a chord that
  /// has held a bar is where the harmony actually moved.
  List<int> _decode(List<List<double>> scores) {
    const r = Analyzer._maxRun;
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

}
