/// Pure-Dart Viterbi DP fretboard fingering optimizer and legato technique detector.
library;

import 'audio_tab_models.dart';
import 'audio_tab_polyphonic.dart' show RawTranscribedNote;
import 'tab.dart' show Tuning;

/// Optimizes string/fret assignments across time slices using Viterbi DP so phrases
/// stay in playable hand positions, minimize jarring neck jumps, and respect [capo].
({List<AudioTabNote> notes, int unplaced}) optimizeTabFingering(
  List<RawTranscribedNote> raw, {
  required Tuning tuning,
  required int capo,
  required TabPosition position,
}) {
  if (raw.isEmpty) return (notes: const [], unplaced: 0);
  final sorted = List<RawTranscribedNote>.from(raw)
    ..sort((a, b) => a.start.compareTo(b.start));

  final slices = <List<RawTranscribedNote>>[];
  for (final n in sorted) {
    if (slices.isNotEmpty && (n.start - slices.last.first.start).abs() <= 0.032) {
      if (!slices.last.any((e) => e.midi == n.midi)) {
        slices.last.add(n);
      }
    } else {
      slices.add([n]);
    }
  }

  final effOpen = [for (final s in tuning.strings) s + capo];
  var unplaced = 0;

  final sliceStates = <List<List<({int s, int f, RawTranscribedNote note})>>>[];
  for (final slice in slices) {
    final usable = <RawTranscribedNote>[];
    for (final n in slice) {
      if (_allStringFrets(n.midi, effOpen, tuning.maxFret).isNotEmpty) {
        usable.add(n);
      } else {
        unplaced++;
      }
    }
    if (usable.isEmpty) continue;
    usable.sort((a, b) => b.confidence.compareTo(a.confidence));
    final trimmed = usable.length > tuning.strings.length
        ? usable.sublist(0, tuning.strings.length)
        : usable;
    final voicings = _candidateVoicings(trimmed, effOpen, tuning.maxFret, position);
    if (voicings.isEmpty) {
      unplaced += trimmed.length;
    } else {
      sliceStates.add(voicings);
    }
  }
  if (sliceStates.isEmpty) return (notes: const [], unplaced: unplaced);

  final dpCost = <List<double>>[];
  final dpPrev = <List<int>>[];

  for (var t = 0; t < sliceStates.length; t++) {
    final states = sliceStates[t];
    final costs = List<double>.filled(states.length, double.infinity);
    final prevs = List<int>.filled(states.length, -1);

    for (var j = 0; j < states.length; j++) {
      final emit = _voicingCost(states[j], position);
      if (t == 0) {
        costs[j] = emit;
      } else {
        final prevStates = sliceStates[t - 1];
        for (var i = 0; i < prevStates.length; i++) {
          final cand = dpCost[t - 1][i] + emit + _transitionCost(prevStates[i], states[j]);
          if (cand < costs[j]) {
            costs[j] = cand;
            prevs[j] = i;
          }
        }
      }
    }
    dpCost.add(costs);
    dpPrev.add(prevs);
  }

  var bestLast = 0;
  for (var j = 1; j < dpCost.last.length; j++) {
    if (dpCost.last[j] < dpCost.last[bestLast]) bestLast = j;
  }
  final chosen = List<List<({int s, int f, RawTranscribedNote note})>>.filled(
    sliceStates.length,
    const [],
  );
  var cur = bestLast;
  for (var t = sliceStates.length - 1; t >= 0; t--) {
    chosen[t] = sliceStates[t][cur];
    cur = dpPrev[t][cur];
  }

  final out = <AudioTabNote>[];
  for (final group in chosen) {
    for (final item in group) {
      out.add(AudioTabNote(
        start: item.note.start,
        dur: item.note.dur,
        midi: item.note.midi,
        stringIndex: item.s,
        fret: item.f,
        confidence: item.note.confidence,
        onsetCertain: item.note.onsetCertain,
      ));
    }
  }
  out.sort((a, b) {
    final cmp = a.start.compareTo(b.start);
    return cmp != 0 ? cmp : a.stringIndex.compareTo(b.stringIndex);
  });
  return (notes: out, unplaced: unplaced);
}

List<({int s, int f})> _allStringFrets(int midi, List<int> effOpen, int maxFret) {
  final out = <({int s, int f})>[];
  for (var s = 0; s < effOpen.length; s++) {
    final f = midi - effOpen[s];
    if (f >= 0 && f <= maxFret) out.add((s: s, f: f));
  }
  return out;
}

List<List<({int s, int f, RawTranscribedNote note})>> _candidateVoicings(
  List<RawTranscribedNote> notes,
  List<int> effOpen,
  int maxFret,
  TabPosition position,
) {
  final candsPerNote = [
    for (final n in notes) _allStringFrets(n.midi, effOpen, maxFret),
  ];
  final results = <({List<({int s, int f, RawTranscribedNote note})> v, double cost})>[];
  final cur = List<({int s, int f, RawTranscribedNote note})?>.filled(notes.length, null);

  void dfs(int idx, int usedMask) {
    if (idx == notes.length) {
      final v = [for (final c in cur) c!];
      results.add((v: v, cost: _voicingCost(v, position)));
      return;
    }
    for (final p in candsPerNote[idx]) {
      final bit = 1 << p.s;
      if ((usedMask & bit) != 0) continue;
      cur[idx] = (s: p.s, f: p.f, note: notes[idx]);
      dfs(idx + 1, usedMask | bit);
    }
  }

  dfs(0, 0);
  results.sort((a, b) => a.cost.compareTo(b.cost));
  return [for (final r in results.take(8)) r.v];
}

double _voicingCost(List<({int s, int f, RawTranscribedNote note})> v, TabPosition pos) {
  var cost = 0.0;
  var minF = 999;
  var maxF = 0;
  final (targetLo, targetHi) = switch (pos) {
    TabPosition.open => (0, 4),
    TabPosition.mid => (4, 9),
    TabPosition.high => (7, 13),
    TabPosition.auto => (0, 6),
  };

  for (final item in v) {
    final f = item.f;
    if (f > 0) {
      if (f < minF) minF = f;
      if (f > maxF) maxF = f;
    }
    if (f == 0 && (pos == TabPosition.open || pos == TabPosition.auto)) {
      cost -= 0.25;
    } else if (f < targetLo) {
      cost += (targetLo - f) * 0.45;
    } else if (f > targetHi) {
      cost += (f - targetHi) * 0.35;
    } else {
      cost += f * 0.04;
    }
  }
  if (maxF > 0 && minF <= maxF) {
    final span = maxF - minF;
    if (span > 3) cost += (span - 3) * 0.7;
    if (span > 4) cost += (span - 4) * 2.5;
  }
  return cost;
}

double _transitionCost(
  List<({int s, int f, RawTranscribedNote note})> prev,
  List<({int s, int f, RawTranscribedNote note})> next,
) {
  double avgFret(List<({int s, int f, RawTranscribedNote note})> g) {
    final fretted = g.where((e) => e.f > 0).toList();
    if (fretted.isEmpty) return 0.0;
    return fretted.fold<int>(0, (a, e) => a + e.f) / fretted.length;
  }

  final f0 = avgFret(prev);
  final f1 = avgFret(next);
  var cost = 0.0;
  if (f0 > 0 && f1 > 0) {
    final jump = (f1 - f0).abs();
    cost += jump * 0.22;
    if (jump > 4) cost += (jump - 4) * 0.55;
  }
  if (prev.length == 1 && next.length == 1) {
    final sJump = (next.first.s - prev.first.s).abs();
    cost += sJump * 0.14;
  }
  return cost;
}

/// Detects hammer-ons, pull-offs, and slides between consecutive legato notes on the same string.
List<AudioTabNote> detectTabTechniques(List<AudioTabNote> notes) {
  if (notes.length < 2) return notes;
  final out = List<AudioTabNote>.from(notes);
  for (var i = 1; i < out.length; i++) {
    final prev = out[i - 1];
    final cur = out[i];
    if (cur.onsetCertain) continue;
    if (cur.stringIndex != prev.stringIndex) continue;
    final dt = cur.start - prev.start;
    if (dt < 0.05 || dt > 0.48) continue;
    final df = cur.fret - prev.fret;
    if (df == 0) continue;
    final tech = df > 0
        ? (df <= 3 ? TabTechnique.hammerOn : TabTechnique.slideUp)
        : (df >= -3 ? TabTechnique.pullOff : TabTechnique.slideDown);
    out[i] = cur.copyWith(technique: tech);
  }
  return out;
}
