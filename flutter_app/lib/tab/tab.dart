/// Note -> tablature assignment and plain-text rendering, ported from the JavaScript reference
/// (js/tab.js) so the same logic and the same output format live in the app.
///
/// Pure Dart: no Flutter imports, so it runs in an isolate and can be tested directly.
library;

import 'dart:math' as math;

class Tuning {
  const Tuning({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.strings,
    required this.labels,
    required this.maxFret,
    this.fretless = false,
  });

  final String id;
  final String nameEn;
  final String nameAr;

  /// Open string pitches, highest string first.
  final List<int> strings;
  final List<String> labels;
  final int maxFret;
  final bool fretless;
}

const tunings = <String, Tuning>{
  'guitar': Tuning(
    id: 'guitar',
    nameEn: 'Guitar (standard)',
    nameAr: 'جيتار (ستاندرد)',
    strings: [64, 59, 55, 50, 45, 40],
    labels: ['e', 'B', 'G', 'D', 'A', 'E'],
    maxFret: 15,
  ),
  'dropd': Tuning(
    id: 'dropd',
    nameEn: 'Guitar (drop D)',
    nameAr: 'جيتار (دروب D)',
    strings: [64, 59, 55, 50, 45, 38],
    labels: ['e', 'B', 'G', 'D', 'A', 'D'],
    maxFret: 15,
  ),
  'bass': Tuning(
    id: 'bass',
    nameEn: 'Bass (4 strings)',
    nameAr: 'باص (4 أوتار)',
    strings: [43, 38, 33, 28],
    labels: ['G', 'D', 'A', 'E'],
    maxFret: 17,
  ),
  'oud': Tuning(
    id: 'oud',
    nameEn: 'Oud (Arabic)',
    nameAr: 'عود (عربي)',
    strings: [60, 55, 50, 45, 41, 36],
    labels: ['C', 'G', 'D', 'A', 'F', 'C'],
    maxFret: 15,
    fretless: true,
  ),
};

class Note {
  const Note({required this.start, required this.dur, required this.midi});
  final double start;
  final double dur;
  final int midi;
}

class TabNote {
  const TabNote({
    required this.stringIndex,
    required this.fret,
    required this.midi,
    required this.length,
    this.hold = false,
  });
  final int stringIndex;
  final int fret;
  final int midi;
  final int length;
  final bool hold;
}

class Tab {
  Tab({
    required this.tuning,
    required this.grid,
    required this.bars,
    required this.cols,
    required this.slot,
    required this.beat,
    required this.unplaced,
    required this.bpm,
    required this.beatsPerBar,
    required this.subdivision,
  });

  final Tuning tuning;
  final List<List<TabNote>?> grid;
  final int bars;
  final int cols;
  final double slot;
  final double beat;
  final List<Note> unplaced;
  final double bpm;
  final int beatsPerBar;
  final int subdivision;

  int get noteCount => grid.fold(0, (a, cell) => a + (cell?.where((n) => !n.hold).length ?? 0));
}

class _Pos {
  const _Pos(this.s, this.fret);
  final int s;
  final int fret;
}

List<_Pos> _positionsFor(int midi, Tuning t) {
  final out = <_Pos>[];
  for (var s = 0; s < t.strings.length; s++) {
    final fret = midi - t.strings[s];
    if (fret >= 0 && fret <= t.maxFret) out.add(_Pos(s, fret));
  }
  return out;
}

/// Assigns all simultaneous notes in [notes] to distinct strings using backtracking search with a
/// comfortable hand-span preference (<= 5 frets), so valid chords are never dropped by a greedy
/// string pick on an earlier note.
List<({Note note, _Pos pos})>? _assignSlice(List<Note> notes, Tuning tuning, int? handPos) {
  if (notes.isEmpty) return const [];
  if (notes.length > tuning.strings.length) return null;

  // Order notes with the fewest candidate string positions first so backtracking prunes fast.
  final items = <({Note note, List<_Pos> cands})>[];
  for (final n in notes) {
    final cands = _positionsFor(n.midi, tuning);
    if (cands.isEmpty) return null;
    items.add((note: n, cands: cands));
  }
  items.sort((a, b) {
    final cmp = a.cands.length.compareTo(b.cands.length);
    return cmp != 0 ? cmp : b.note.midi.compareTo(a.note.midi);
  });

  double noteCost(_Pos c) {
    // Low positions first: a note that fits near the nut belongs there.
    var cost = c.s * 0.02;
    cost += c.fret <= 7 ? c.fret * 0.06 : 0.42 + (c.fret - 7) * 0.12;
    if (c.fret > 0 && c.fret <= 4) cost -= 0.15;
    if (handPos != null) {
      final jump = (c.fret - handPos).abs();
      cost += jump * 0.10;
      if (jump > 5) cost += (jump - 5) * 0.05;
    }
    return cost;
  }

  List<_Pos>? bestChosen;
  var bestTotalCost = double.infinity;
  final current = List<_Pos?>.filled(items.length, null);

  void dfs(int idx, int usedMask, double costSoFar, int minFret, int maxFret) {
    if (costSoFar >= bestTotalCost) return;
    if (idx == items.length) {
      var total = costSoFar;
      if (maxFret > 0 && minFret <= maxFret) {
        final span = maxFret - minFret;
        if (span > 4) total += (span - 4) * 0.6;
        if (span > 5) total += (span - 5) * 2.5;
      }
      if (total < bestTotalCost) {
        bestTotalCost = total;
        bestChosen = [for (final p in current) p!];
      }
      return;
    }
    for (final c in items[idx].cands) {
      final bit = 1 << c.s;
      if ((usedMask & bit) != 0) continue;
      current[idx] = c;
      final nMin = c.fret > 0 ? math.min(minFret, c.fret) : minFret;
      final nMax = c.fret > 0 ? math.max(maxFret, c.fret) : maxFret;
      dfs(idx + 1, usedMask | bit, costSoFar + noteCost(c), nMin, nMax);
    }
  }

  dfs(0, 0, 0.0, 999, 0);
  if (bestChosen == null) return null;
  return [
    for (var i = 0; i < items.length; i++) (note: items[i].note, pos: bestChosen![i]),
  ];
}

/// Build a tab from notes in seconds. `subdivision` is sixteenths per beat.
Tab buildTab(
  List<Note> notes,
  String tuningId, {
  int subdivision = 4,
  int beatsPerBar = 4,
  double bpm = 100,
  double startOffset = 0,
}) {
  final tuning = tunings[tuningId] ?? tunings['guitar']!;
  final safeBpm = bpm > 0 ? bpm : 100.0;
  final safeSub = subdivision > 0 ? subdivision : 4;
  final safeBeats = beatsPerBar > 0 ? beatsPerBar : 4;
  final beat = 60.0 / safeBpm;
  final slot = beat / safeSub;
  final cols = safeSub * safeBeats;
  final unplaced = <Note>[];

  final slots = <int, List<Note>>{};
  final lowest = tuning.strings.reduce((a, b) => a < b ? a : b);
  final highest = tuning.strings.reduce((a, b) => a > b ? a : b) + tuning.maxFret;
  for (final n in notes) {
    if (n.midi < lowest || n.midi > highest) {
      unplaced.add(n);
      continue;
    }
    final t = (n.start - startOffset) / slot;
    final k = t.round();
    if (k < 0) {
      unplaced.add(n);
      continue;
    }
    slots.putIfAbsent(k, () => []).add(n);
  }

  final keys = slots.keys.toList()..sort();
  final totalSlots = keys.isEmpty ? 0 : keys.last + 1;
  final bars = (totalSlots / cols).ceil();
  final grid = List<List<TabNote>?>.filled(bars * cols, null);
  int? handPos;

  for (final k in keys) {
    final slice = slots[k]!;
    // Simultaneous notes that are really the same pitch are one note (keep longest duration).
    final uniq = <Note>[];
    for (final n in slice) {
      final existing = uniq.indexWhere((u) => u.midi == n.midi);
      if (existing < 0) {
        uniq.add(n);
      } else if (n.dur > uniq[existing].dur) {
        uniq[existing] = n;
      }
    }
    final assigned = _assignSlice(uniq, tuning, handPos);
    if (assigned == null) {
      unplaced.addAll(uniq);
      continue;
    }
    final fretted = assigned.where((a) => a.pos.fret > 0).toList();
    if (fretted.isNotEmpty) {
      handPos = (fretted.map((a) => a.pos.fret).reduce((a, b) => a + b) / fretted.length).round();
    }
    grid[k] = [
      for (final a in assigned)
        TabNote(
          stringIndex: a.pos.s,
          fret: a.pos.fret,
          midi: a.note.midi,
          length: (a.note.dur / slot).round().clamp(1, cols),
        ),
    ];
  }

  return Tab(
    tuning: tuning,
    grid: grid,
    bars: bars,
    cols: cols,
    slot: slot,
    beat: beat,
    unplaced: unplaced,
    bpm: safeBpm,
    beatsPerBar: safeBeats,
    subdivision: safeSub,
  );
}

/// The band's plain-text format: bar numbers above, one line per string from high e to low E,
/// three characters per sixteenth, `|` between bars, `~` for a held note.
String renderTabText(Tab tab) {
  final tuning = tab.tuning;
  // a copy: the held notes below are added while rendering, and a second export must read the same
  final grid = <List<TabNote>?>[for (final cell in tab.grid) cell == null ? null : [...cell]];
  final bars = tab.bars;
  final cols = tab.cols;
  final lines = <String>[];

  // the ruler's bar lines sit in the same column as the string lines' below it: four characters of
  // string label, then the bar line
  var ruler = '    |';
  for (var b = 0; b < bars; b++) {
    final num = 'M${b + 1}';
    ruler += '$num${' ' * (cols * 3 - num.length).clamp(0, 999)}|';
  }
  lines.add(ruler);

  for (var s = 0; s < tuning.strings.length; s++) {
    var line = '${'${tuning.labels[s]} '.padRight(4, ' ')}|';
    for (var c = 0; c < bars * cols; c++) {
      final cell = grid[c] ?? const <TabNote>[];
      final note = cell.where((h) => h.stringIndex == s && !h.hold).toList();
      final hold = cell.any((h) => h.stringIndex == s && h.hold);
      var cellText = '---';
      if (note.isNotEmpty) {
        final n = note.first;
        cellText = n.fret == 0 ? '0--' : '${'${n.fret}'.padLeft(2, ' ')} ';
        for (var k = 1; k < n.length && c + k < bars * cols; k++) {
          final cc = c + k;
          final occupied = grid[cc]?.any((h) => h.stringIndex == s && !h.hold) ?? false;
          if (occupied) break;
          final cellList = grid[cc] ?? <TabNote>[];
          if (!cellList.any((h) => h.stringIndex == s && h.hold)) {
            cellList.add(TabNote(stringIndex: s, fret: -1, midi: n.midi, length: 1, hold: true));
          }
          grid[cc] = cellList;
        }
      } else if (hold) {
        cellText = '~~~';
      }
      line += cellText;
      if ((c + 1) % cols == 0) line += '|';
    }
    lines.add(line);
  }
  return lines.join('\n');
}
