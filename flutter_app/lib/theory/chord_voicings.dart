/// Pure-Dart guitar chord voicing generator for all 12 roots, standard qualities, and slash chords.
///
/// Voicings are 6-element lists `[e, B, G, D, A, E]` (thin string to thick string), where `null`
/// means muted and `0` means open. Both `ChordSynth` and the fretboard widgets read from here so
/// what the player sees on the neck is always what the app strums.
library;

const List<int> kStandardOpenMidi = [64, 59, 55, 50, 45, 40];

const Map<String, int> _rootPcs = {
  'C': 0,
  'B#': 0,
  'C#': 1,
  'Db': 1,
  'D': 2,
  'D#': 3,
  'Eb': 3,
  'E': 4,
  'Fb': 4,
  'F': 5,
  'E#': 5,
  'F#': 6,
  'Gb': 6,
  'G': 7,
  'G#': 8,
  'Ab': 8,
  'A': 9,
  'A#': 10,
  'Bb': 10,
  'B': 11,
  'Cb': 11,
};

/// Canonical open-position shapes in first position. Keyed by `(rootPc, normalizedQuality)`.
const Map<(int, String), List<int?>> _openShapes = {
  // C
  (0, ''): [0, 1, 0, 2, 3, null],
  (0, 'maj7'): [0, 0, 0, 2, 3, null],
  (0, '7'): [0, 1, 3, 2, 3, null],
  (0, 'sus2'): [3, 3, 0, 0, 3, null],
  (0, 'sus4'): [1, 1, 0, 3, 3, null],
  (0, 'add9'): [0, 3, 0, 2, 3, null],
  // D
  (2, ''): [2, 3, 2, 0, null, null],
  (2, 'm'): [1, 3, 2, 0, null, null],
  (2, '7'): [2, 1, 2, 0, null, null],
  (2, 'maj7'): [2, 2, 2, 0, null, null],
  (2, 'm7'): [1, 1, 2, 0, null, null],
  (2, 'sus2'): [0, 3, 2, 0, null, null],
  (2, 'sus4'): [3, 3, 2, 0, null, null],
  // E
  (4, ''): [0, 0, 1, 2, 2, 0],
  (4, 'm'): [0, 0, 0, 2, 2, 0],
  (4, '7'): [0, 0, 1, 0, 2, 0],
  (4, 'maj7'): [0, 0, 1, 1, 2, 0],
  (4, 'm7'): [0, 0, 0, 0, 2, 0],
  (4, 'sus4'): [0, 0, 2, 2, 2, 0],
  // F
  (5, ''): [1, 1, 2, 3, 3, 1],
  (5, 'maj7'): [0, 1, 2, 3, null, null],
  // G
  (7, ''): [3, 0, 0, 0, 2, 3],
  (7, '7'): [1, 0, 0, 0, 2, 3],
  (7, 'maj7'): [2, 0, 0, 0, 2, 3],
  (7, 'sus4'): [3, 1, 0, 0, 3, 3],
  // A
  (9, ''): [0, 2, 2, 2, 0, null],
  (9, 'm'): [0, 1, 2, 2, 0, null],
  (9, '7'): [0, 2, 0, 2, 0, null],
  (9, 'maj7'): [0, 2, 1, 2, 0, null],
  (9, 'm7'): [0, 1, 0, 2, 0, null],
  (9, 'sus2'): [0, 0, 2, 2, 0, null],
  (9, 'sus4'): [0, 3, 2, 2, 0, null],
  // B
  (11, '7'): [2, 0, 2, 1, 2, null],
};

/// Movable E-shape barre voicing with root on low E (string 5) at fret [f].
List<int?> _eShape(int f, String quality) => switch (quality) {
      'm' => [f, f, f, f + 2, f + 2, f],
      '7' => [f, f, f + 1, f, f + 2, f],
      'maj7' => [null, f, f + 1, f + 1, null, f],
      'm7' => [f, f, f, f, f + 2, f],
      'dim' => [null, null, f, f + 2, f + 1, f],
      'aug' => [null, f + 1, f + 1, f + 2, f + 3, f],
      'sus2' => [null, f, f + 4, f + 2, f + 2, f],
      'sus4' => [f, f, f + 2, f + 2, f + 2, f],
      'm7b5' => [null, null, f, f, f + 1, f],
      '6' => [null, f + 2, f + 1, f + 2, f + 2, f],
      'add9' => [f, f, f + 1, f + 4, f + 2, f],
      _ => [f, f, f + 1, f + 2, f + 2, f],
    };

/// Movable A-shape barre voicing with root on A (string 4) at fret [f].
List<int?> _aShape(int f, String quality) => switch (quality) {
      'm' => [f, f + 1, f + 2, f + 2, f, null],
      '7' => [f, f + 2, f, f + 2, f, null],
      'maj7' => [f, f + 2, f + 1, f + 2, f, null],
      'm7' => [f, f + 1, f, f + 2, f, null],
      'dim' => [null, f + 1, f + 2, f + 1, f, null],
      'aug' => [f + 1, f + 2, f + 2, f + 3, f, null],
      'sus2' => [f, f, f + 2, f + 2, f, null],
      'sus4' => [f, f + 3, f + 2, f + 2, f, null],
      'm7b5' => [null, f + 1, f, f + 1, f, null],
      '6' => [f + 2, f + 2, f + 2, f + 2, f, null],
      'add9' => [f, f + 2, f + 4, f + 2, f, null],
      _ => [f, f + 2, f + 2, f + 2, f, null],
    };

String _normalizeQuality(String raw) {
  final q = raw.trim();
  if (q.isEmpty || q == 'maj') return '';
  if (q == 'min' || q == '-') return 'm';
  if (q == 'min7' || q == '-7') return 'm7';
  if (q == 'M7' || q == 'Δ7' || q == 'Δ') return 'maj7';
  if (q == '°' || q == 'o' || q == 'dim7') return 'dim';
  if (q == 'ø' || q == 'ø7') return 'm7b5';
  if (q == '+') return 'aug';
  if (q == 'sus') return 'sus4';
  return q;
}

/// Real, playable guitar voicing `[e, B, G, D, A, E]` for any chord name (all 12 roots, qualities
/// `''`, `'m'`, `'7'`, `'maj7'`, `'m7'`, `'dim'`, `'aug'`, `'sus2'`, `'sus4'`, `'m7b5'`, `'6'`,
/// `'add9'`, and slash chords such as `'C/G'`, `'D/F#'`, `'G/B'`).
List<int?> voicingForChord(String chord) {
  final trimmed = chord.trim();
  if (trimmed.isEmpty) return List<int?>.from(_openShapes[(0, '')]!);

  final slashParts = trimmed.split('/');
  final basePart = slashParts.first.trim();
  final bassPart = slashParts.length > 1 ? slashParts[1].trim() : null;

  final m = RegExp(r'^([A-G][#b]?)(.*)$').firstMatch(basePart);
  if (m == null) return List<int?>.from(_openShapes[(0, '')]!);

  final rootPc = _rootPcs[m.group(1)!] ?? 0;
  final quality = _normalizeQuality(m.group(2) ?? '');

  List<int?> shape;
  final open = _openShapes[(rootPc, quality)];
  if (open != null) {
    shape = List<int?>.from(open);
  } else {
    final fE = (rootPc - 4 + 12) % 12; // fret on low E string
    final fA = (rootPc - 9 + 12) % 12; // fret on A string
    // sus2 is much cleaner on the A-shape (span 2 vs span 4 on E-shape); otherwise pick the
    // lower neck position so chords stay near the nut.
    final useA = quality == 'sus2'
        ? (fA <= 7 || fA <= fE)
        : (fA <= fE);
    shape = useA ? _aShape(fA, quality) : _eShape(fE, quality);
  }

  if (bassPart != null && bassPart.isNotEmpty) {
    final bm = RegExp(r'^([A-G][#b]?)').firstMatch(bassPart);
    final bassPc = bm != null ? _rootPcs[bm.group(1)!] : null;
    if (bassPc != null) {
      shape = _applySlashBass(shape, bassPc);
    }
  }
  return shape;
}

List<int?> _applySlashBass(List<int?> shape, int bassPc) {
  // Check if the lowest sounding note already has bassPc
  for (var s = 5; s >= 0; s--) {
    final f = shape[s];
    if (f != null) {
      if ((kStandardOpenMidi[s] + f) % 12 == bassPc) return shape;
      break;
    }
  }
  final fretted = [for (final f in shape) if (f != null && f > 0) f];
  final anchor = fretted.isEmpty ? 2 : fretted.reduce((a, b) => a < b ? a : b);

  // Try putting the slash bass on string 5 (low E) within reachable span
  final f5 = (bassPc - 4 + 12) % 12;
  if (f5 == 0 || (f5 - anchor).abs() <= 3 || (anchor <= 3 && f5 <= 4)) {
    final out = List<int?>.from(shape);
    out[5] = f5;
    return out;
  }
  // Otherwise try string 4 (A string) and mute string 5
  final f4 = (bassPc - 9 + 12) % 12;
  if (f4 == 0 || (f4 - anchor).abs() <= 3 || (anchor <= 3 && f4 <= 4)) {
    final out = List<int?>.from(shape);
    out[5] = null;
    out[4] = f4;
    return out;
  }
  // Fallback: place bass on whichever of E or A is closest to anchor
  final out = List<int?>.from(shape);
  if ((f5 - anchor).abs() <= (f4 - anchor).abs()) {
    out[5] = f5;
  } else {
    out[5] = null;
    out[4] = f4;
  }
  return out;
}
