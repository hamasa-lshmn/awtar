import '../arrange/arrangement.dart' show chordTones, nearestPitch, pitchClass;
import '../l10n/strings.dart';
import '../models/song_analysis.dart';
import '../widgets/fretboard.dart' show voicingFor;

const _names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

/// A note as a player writes it: pitch class and octave, C4 = middle C.
String noteName(int midi) => '${_names[midi % 12]}${midi ~/ 12 - 1}';

/// One player's part as it goes on a printed page: the line itself, and the sentence under it that
/// says what it is and what it is not.
class PartSheet {
  const PartSheet({
    required this.id,
    required this.name,
    required this.role,
    required this.line,
    required this.note,
    this.chartOnly = false,
    this.strokes = const [],
    this.strokeBars = const [],
  });

  /// 'flute', 'piano', 'guitar', 'voice': what the part is, independent of the language on screen.
  final String id;

  final String name;
  final String role;
  final String line;
  final String note;

  /// True when the analysis has nothing for this player beyond the chord chart: the page then says
  /// so and prints the chart once, instead of dressing the chart up as a part.
  final bool chartOnly;

  /// The strumming hand, when the part has one: one entry per beat in the window.
  final List<({double time, bool down, bool struck})> strokes;
  final List<Bar> strokeBars;
}

/// The chord chart of these bars, once, with each chord change kept.
String chartLine(List<Bar> bars) {
  final out = <String>[];
  for (final b in bars) {
    for (final p in b.parts) {
      if (out.isEmpty || out.last != p.chord) out.add(p.chord);
    }
  }
  return out.join(' · ');
}

/// The piano part: each chord with its voicing spelled out in note names, one chord a line, and the
/// inversion named where the chart itself carries a slash bass. Nothing is invented: the pitches
/// come from the chord's own tones, placed above the left hand's register.
String pianoLine(List<Bar> bars, {int max = 6, Strings s = const StringsAr()}) {
  final seen = <String>[];
  for (final b in bars) {
    for (final p in b.parts) {
      if (!seen.contains(p.chord)) seen.add(p.chord);
    }
  }
  return seen.take(max).map((c) => _pianoRow(c, s)).join('\n');
}

String _pianoRow(String chord, Strings s) {
  final slash = chord.split('/');
  final symbol = slash.first;
  final bassPc = slash.length > 1 ? pitchClass(slash[1]) : null;
  final tones = chordTones(symbol);

  final pitches = <int>[];
  if (bassPc != null) pitches.add(nearestPitch(bassPc, 40)); // the left hand, near E2
  final floor = pitches.isEmpty ? 55 : 48;
  final upper = tones.map((pc) => nearestPitch(pc, floor)).toSet().toList()..sort();
  pitches.addAll(upper);

  final spelled = pitches.map(noteName).join(' ');
  final inversion = bassPc == null ? '' : ' · ${_inversionName(symbol, bassPc, s)}';
  return '$chord  $spelled$inversion';
}

String _inversionName(String chord, int bassPc, Strings s) {
  final root = pitchClass(chord);
  final interval = (bassPc - root + 12) % 12;
  if (interval == root % 12 && interval == 0) return s.pianoRoot;
  return switch (interval) {
    3 || 4 => s.pianoInv1,
    7 => s.pianoInv2,
    10 || 11 => s.pianoInv3,
    _ => s.pianoBass(_names[bassPc]),
  };
}

/// A chord's fingering the way a guitarist writes it: low E first, x for a string left out.
String shapeText(String chord) {
  final shape = voicingFor(chord);
  final out = <String>[];
  for (final fret in shape) {
    out.add(fret == null ? 'x' : '$fret');
  }
  return out.reversed.join('');
}

/// The guitar part as a player reads it: the shape, not the chord name.
String shapesLine(List<Bar> bars, {String Function(String)? shapeText, int max = 5}) {
  final shape = shapeText ?? (c) => '';
  if (shapeText == null) {
    return _guitarRows(bars, max);
  }
  final seen = <String>[];
  for (final b in bars) {
    for (final p in b.parts) {
      if (!seen.contains(p.chord)) seen.add(p.chord);
    }
  }
  return seen.take(max).map((c) => '$c ${shape(c)}').join(' · ');
}

String _guitarRows(List<Bar> bars, int max) {
  final seen = <String>[];
  for (final b in bars) {
    for (final p in b.parts) {
      if (!seen.contains(p.chord)) seen.add(p.chord);
    }
  }
  return seen.take(max).map((c) => '$c ${shapeText(c)}').join(' · ');
}

/// The line of notes as the player reads them, an octave label on every note.
String notesLine(List<int> midis, {int max = 16}) =>
    midis.take(max).map(noteName).join(' ');
