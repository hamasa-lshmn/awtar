part of '../pipeline.dart';

extension AnalyzerBarStage on Analyzer {
  // ---------------------------------------------------------------- bars

  /// Bars from the per-beat chords: four beats each, the first weighed less than the rest.
  List<AnalyzedBar> _barsAtPhase(List<ChordFrame> chords, List<double> beats,
      int phase, List<int> bassPerBeat) {
    final bars = <AnalyzedBar>[];
    for (var i = phase; i < beats.length - 1; i += 4) {
      final end = math.min(i + 4, beats.length - 1);
      if (end <= i) break;
      final counts = <String, double>{};
      final bassVotes = <int, int>{};
      for (var b = i; b < end; b++) {
        if (b >= chords.length) continue;
        final weight = b == i ? Analyzer.firstBeatWeight : 1.0;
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
          final rootPc = pitchClassOf(best.key);
          final bassPc = top.key;
          if (Analyzer.slashChords &&
              bassPc != rootPc &&
              isChordToneOf(rootPc, best.key, bassPc)) {
            best = MapEntry('${best.key}/${nameOf(bassPc)}', best.value);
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
          final weight = b == i ? Analyzer.firstBeatWeight : 1.0;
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
      List<ChordFrame> chords, List<double> beats, int from, int to) {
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
      List<ChordFrame> chords, List<double> beats, List<int> bassPerBeat) {
    if (beats.length < 5) return _barsAtPhase(chords, beats, 0, bassPerBeat);
    var best = _barsAtPhase(chords, beats, 0, bassPerBeat);
    var bestScore = _gridScore(best);
    if (Analyzer.chooseBarPhase) {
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

}
