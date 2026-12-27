/// Capo transposition: with a capo at fret N the player fingers shapes N semitones lower than the
/// chord that actually sounds. Everything here is real transposition — the shapes, the suggestion,
/// and the tab offsets all come from the same arithmetic, so the label cannot drift from the music.
///
/// Pure Dart (no Flutter imports) so it can be tested on its own.
library;

import 'dart:math' as math;

const _sharpNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const _flatNames = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
const _guitarMajorNames = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
const _guitarMinorNames = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'G#', 'A', 'Bb', 'B'];

/// Shapes that can be played open, with no barre, in first position.
const openShapeNames = {
  'C', 'D', 'E', 'G', 'A', 'Am', 'Dm', 'Em', 'E7', 'A7', 'D7', 'G7', 'C7', 'B7',
  'Cmaj7', 'Fmaj7', 'Am7', 'Em7', 'Dm7', 'Gsus4', 'Dsus4', 'Asus4', 'Csus2',
};

/// Chords that need a barre in their common shape.
const barreShapeNames = {'F', 'Fm', 'F#', 'F#m', 'Bm', 'B', 'Bbm', 'Gm', 'C#m', 'D#m', 'A#m'};

int pitchClassOf(String chord) {
  final m = RegExp(r'^([A-G][#b]?)').firstMatch(chord);
  if (m == null) return 0;
  final name = m.group(1)!;
  final idx = _sharpNames.indexOf(name);
  if (idx >= 0) return idx;
  final flat = _flatNames.indexOf(name);
  return flat >= 0 ? flat : 0;
}

String qualityOf(String chord) =>
    chord.split('/').first.replaceFirst(RegExp(r'^[A-G][#b]?'), '');

/// The shape to finger for [chord] with a capo at [capo] frets: the same sounding chord, written as
/// a shape that many semitones lower. Slash bass notes are transposed alongside the root.
String shapeFor(String chord, int capo) {
  if (capo == 0) return chord;
  final slashIdx = chord.indexOf('/');
  final base = slashIdx >= 0 ? chord.substring(0, slashIdx) : chord;
  final bass = slashIdx >= 0 ? chord.substring(slashIdx + 1) : null;

  final pc = (pitchClassOf(base) - capo + 120) % 12;
  final quality = qualityOf(base);
  final isMinor = quality.startsWith('m') && !quality.startsWith('maj');

  // Prefer an open-shape spelling first, then the spelling a guitarist reads naturally.
  final sharp = '${_sharpNames[pc]}$quality';
  final flat = '${_flatNames[pc]}$quality';
  String transposedBase;
  if (openShapeNames.contains(sharp)) {
    transposedBase = sharp;
  } else if (openShapeNames.contains(flat)) {
    transposedBase = flat;
  } else {
    final preferred = isMinor ? _guitarMinorNames[pc] : _guitarMajorNames[pc];
    transposedBase = '$preferred$quality';
  }

  if (bass == null || bass.isEmpty) return transposedBase;
  final bassPc = (pitchClassOf(bass) - capo + 120) % 12;
  final bassName = isMinor ? _guitarMinorNames[bassPc] : _guitarMajorNames[bassPc];
  return '$transposedBase/$bassName';
}

bool needsBarre(String chord) {
  final base = chord.split('/').first;
  if (barreShapeNames.contains(base)) return true;
  return !openShapeNames.contains(base);
}

class CapoSuggestion {
  const CapoSuggestion({
    required this.capo,
    required this.shapes,
    required this.openCount,
    required this.barreCount,
    required this.sounding,
  });

  final int capo;

  /// The shape to finger for each chord of the song, in order.
  final List<String> shapes;
  final int openCount;
  final int barreCount;
  final List<String> sounding;
}

/// The capo that lets the most of the song be played with open shapes and no barre. Ties go to the
/// lower capo, because a lower capo keeps the guitar sounding like itself.
CapoSuggestion suggestCapoFor(List<String> chords) {
  CapoSuggestion? best;
  for (var capo = 0; capo <= 7; capo++) {
    final shapes = chords.map((c) => shapeFor(c, capo)).toList();
    final open = shapes.where((s) => !needsBarre(s)).length;
    final barre = shapes.length - open;
    final candidate = CapoSuggestion(
      capo: capo,
      shapes: shapes,
      openCount: open,
      barreCount: barre,
      sounding: chords,
    );
    if (best == null ||
        candidate.barreCount < best.barreCount ||
        (candidate.barreCount == best.barreCount && candidate.capo < best.capo)) {
      best = candidate;
    }
  }
  return best!;
}

/// Fret numbers for the tab, measured from the capo: the tab says "3" when the finger is three
/// frets above the capo, which is what a player reads. A fret behind the capo (including an open
/// string at fret 0 when capo > 0) cannot be played and maps to null rather than colliding with the
/// capoed fret 0.
List<int?> fretsAboveCapo(List<int?> frets, int capo) {
  if (capo == 0) return frets;
  return frets.map((f) {
    if (f == null) return null;
    final above = f - capo;
    return above < 0 ? null : above;
  }).toList();
}

/// How many of the song's chords have a known open voicing at this capo — used to explain the
/// suggestion in words.
int openShapeCountAt(List<String> chords, int capo) =>
    chords.where((c) => !needsBarre(shapeFor(c, capo))).length;

/// Distance in semitones between the sounding chord and the shape, for the display.
int capoShift(int capo) => math.min(capo, 12 - capo);
