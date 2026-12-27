/// Key and maqam overrides.
///
/// The analysis decides a key from the recording, and it can be wrong — the same chords can be
/// heard in C major or in A minor, and a maqam has no key signature at all. When the player says
/// "this is A minor", nothing about the audio changes: the chords are the pitches that were
/// played. What changes is which scale those chords are read against, which degree of it each
/// bar sits on, and — where the analysis and the chosen scale disagree about a chord's quality —
/// the chord's name, and with it the shape the tab draws.
///
/// That distinction is the whole design here. The override is a lens on the recording, not a
/// transposition of it: transposing is the capo's job, and doing it in both places would move the
/// music twice.
///
/// Pure Dart (no Flutter imports) so it can be tested on its own.
library;

import '../models/song_analysis.dart';
import '../l10n/strings.dart';
import 'scales.dart';

const _sharpNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const _flatNames = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];

int pitchClassOfNote(String name) {
  final i = _sharpNames.indexOf(name);
  if (i >= 0) return i;
  final f = _flatNames.indexOf(name);
  return f >= 0 ? f : 0;
}

/// A chord name split into its root and everything after it, so it can be renamed and written
/// back without guessing.
class ChordSymbol {
  const ChordSymbol(this.root, this.quality);

  final int root;

  /// Everything after the root letter: '', 'm', '7', 'maj7', 'm7', 'sus4', 'dim' ...
  final String quality;

  static final _pattern = RegExp(r'^([A-G][#b]?)(.*)$');

  static ChordSymbol parse(String name) {
    final m = _pattern.firstMatch(name.trim());
    if (m == null) return const ChordSymbol(0, '');
    return ChordSymbol(pitchClassOfNote(m.group(1)!), m.group(2) ?? '');
  }

  String get name => '${_sharpNames[root % 12]}$quality';

  bool get isMinorish => quality.startsWith('m') && !quality.startsWith('maj');
  bool get hasSeventh => quality.contains('7');
  bool get isSus => quality.startsWith('sus');
}

/// One scale or maqam, as a set of degrees from a tonic.
class Mode {
  const Mode({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.semis,
    required this.cents,
    required this.isMaqam,
  });

  final String id;
  final String nameAr;
  final String nameEn;

  /// Semitones from the tonic for each degree, seven of them (the octave is implied).
  final List<int> semis;

  /// How far each degree sits off the nearest equal-tempered semitone, in cents. All zero for a
  /// 12-tone scale; a maqam's half-flats are what make it a maqam.
  final List<int> cents;
  final bool isMaqam;

  bool get isQuarterTone => cents.any((c) => c.abs() >= 25);

  /// A mode built from one of the app's scales.
  factory Mode.fromScale(Scale s) {
    final semis = <int>[];
    var acc = 0;
    for (var i = 0; i < s.steps.length; i++) {
      semis.add(acc);
      acc += s.steps[i];
    }
    return Mode(
      id: s.id,
      nameAr: s.nameAr,
      nameEn: s.nameEn,
      semis: semis,
      cents: List<int>.filled(semis.length, 0),
      isMaqam: false,
    );
  }

  /// A mode built from one row of the maqam data.
  factory Mode.fromMaqam(Map<String, dynamic> json) {
    final degrees = (json['degrees'] as List).cast<Map<String, dynamic>>();
    final semis = <int>[];
    final cents = <int>[];
    for (final d in degrees) {
      if (semis.length == 7) break; // the eighth degree is the octave
      semis.add((d['semi'] as num).round());
      cents.add((d['cents'] as num).round());
    }
    while (semis.length < 7) {
      semis.add(0);
      cents.add(0);
    }
    return Mode(
      id: json['id'] as String,
      nameAr: json['ar'] as String,
      nameEn: json['en'] as String,
      semis: semis,
      cents: cents,
      isMaqam: true,
    );
  }

  List<int> pitchClassesFrom(int root) => [for (final s in semis) (root + s) % 12];

  /// Which degree of this mode [pc] is from [root], 1..7, or null when it is outside the mode.
  int? degreeOf(int pc, int root) {
    for (var i = 0; i < semis.length; i++) {
      if ((root + semis[i]) % 12 == pc) return i + 1;
    }
    return null;
  }

  /// A maqam's chords are not built by stacking equal-tempered thirds, so a maqam never renames a
  /// chord and never offers a set of key chords. Only the equal-tempered scales do.
  bool get canCorrect => !isMaqam;

  /// The triad stacked on degree [degree] (1..7): 'major', 'minor', 'dim' or 'aug'.
  ///
  /// Only meaningful for an equal-tempered seven-note scale — a maqam's degrees include quarter
  /// tones, and stacking equal-tempered thirds on them would invent chords that are not in the
  /// music.
  String? triadOn(int degree) {
    if (isMaqam || semis.length < 7) return null;
    final i = degree - 1;
    final third = (semis[(i + 2) % 7] - semis[i] + 12) % 12;
    final fifth = (semis[(i + 4) % 7] - semis[i] + 12) % 12;
    if (third == 4 && fifth == 7) return 'major';
    if (third == 3 && fifth == 7) return 'minor';
    if (third == 3 && fifth == 6) return 'dim';
    if (third == 4 && fifth == 8) return 'aug';
    return null;
  }
}

/// The key the analysis named, as a root and a mode id.
class DetectedKey {
  const DetectedKey(this.root, this.modeId, this.label);
  final int root;
  final String modeId; // 'major' or 'minor'
  final String label;

  /// Parse the pipeline's key name, e.g. "C major" or "A minor".
  factory DetectedKey.parse(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final root = parts.isEmpty ? 0 : pitchClassOfNote(parts.first);
    final isMinor = parts.length > 1 && parts[1].toLowerCase().startsWith('min');
    return DetectedKey(root, isMinor ? 'minor' : 'major', name);
  }
}

/// A player's choice: which tonic, which mode, and whether the chart's chord qualities should be
/// corrected where the mode disagrees with them.
///
/// [correct] is off by default and stays off for a maqam. A chord whose quality contradicts the
/// scale is usually a deliberate borrowed chord or a secondary dominant, not an analysis mistake —
/// E7 in C major is the dominant of the relative minor, and rewriting it to Em7 would be wrong. So
/// the player turns the correction on after seeing exactly which chords it would rename.
/// The same song, renamed through a chosen mode: every bar gets its new chord name and the degree
/// of the mode it sits on. A bar that changes chord inside itself is renamed segment by segment,
/// because the sheet prints the segments; renaming only the bar's first chord left the printed
/// chords reading the analysis' original key while the degrees beside them moved.
SongAnalysis applyKeyToSong(SongAnalysis song, Mode mode, int root,
    {bool correct = false, Strings s = const StringsAr()}) {
  final keyed = applyKey([for (final b in song.bars) b.chord], mode, root,
      correct: correct, s: s);
  return song.copyWith(
    key: keyed.label,
    bars: [
      for (var i = 0; i < song.bars.length; i++)
        _rekeyBar(song.bars[i], keyed.bars[i].chord, keyed.bars[i].degree, mode, root,
            correct: correct),
    ],
  );
}

Bar _rekeyBar(Bar bar, String chord, int? degree, Mode mode, int root,
    {required bool correct}) {
  final parts = bar.chords;
  if (parts == null) return bar.copyWith(chord: chord, degree: degree);
  final keyedParts = <BarChord>[];
  for (final part in parts) {
    final one = applyKey([part.chord], mode, root, correct: correct).bars.first;
    keyedParts.add(BarChord(
        start: part.start,
        end: part.end,
        chord: one.chord,
        confidence: part.confidence,
        degree: one.degree));
  }
  return bar.copyWith(chord: chord, degree: degree, chords: keyedParts);
}

class KeyOverride {
  const KeyOverride({required this.root, required this.modeId, this.correct = false});

  final int root;
  final String modeId;
  final bool correct;

  Map<String, dynamic> toJson() => {'root': root, 'modeId': modeId, 'correct': correct};

  static KeyOverride? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final root = json['root'];
    final modeId = json['modeId'];
    if (root is! num || modeId is! String) return null;
    return KeyOverride(
      root: ((root.toInt() % 12) + 12) % 12,
      modeId: modeId,
      correct: json['correct'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KeyOverride &&
      other.root == root &&
      other.modeId == modeId &&
      other.correct == correct;

  @override
  int get hashCode => Object.hash(root, modeId, correct);
}

/// One bar after the override: the name to draw, and its degree in the chosen mode.
class KeyedBar {
  const KeyedBar({required this.chord, required this.detected, required this.degree});
  final String chord;
  final String detected;
  final int? degree;

  bool get changed => chord != detected;
}

class KeyedSong {
  const KeyedSong({
    required this.bars,
    required this.label,
    required this.pcs,
    required this.mode,
    required this.keyChords,
  });

  final List<KeyedBar> bars;
  final String label;

  /// The mode's pitch classes from the chosen tonic, root first.
  final List<int> pcs;
  final Mode mode;

  /// The chords that live in this key, degree by degree: what the app suggests from. Empty for a
  /// maqam, whose quarter-tone degrees carry no equal-tempered triad.
  final List<KeyChord> keyChords;

  int get changedCount => bars.where((b) => b.changed).length;
  int get inModeCount => bars.where((b) => b.degree != null).length;
}

/// One chord of the key, with its degree and the numeral a player reads.
class KeyChord {
  const KeyChord({required this.degree, required this.chord, required this.numeral});
  final int degree;
  final String chord;
  final String numeral;
}

/// Apply a mode and tonic to a run of analysed chords.
///
/// The tonic is a lens, not a transpose: the chords keep the pitches that were played. What the
/// override changes is the degree each bar sits on, the scale the app works from, and — only when
/// the player asked for it — a chord's quality where the mode reads that root differently.
KeyedSong applyKey(List<String> detectedChords, Mode mode, int root,
    {bool correct = false, Strings s = const StringsAr()}) {
  final bars = <KeyedBar>[];
  for (final raw in detectedChords) {
    final sym = ChordSymbol.parse(raw);
    final degree = mode.degreeOf(sym.root, root);
    var name = raw; // a name the mode agrees with is written back exactly as it was spelled
    if (correct && degree != null) {
      final triad = mode.triadOn(degree);
      final quality = _qualityFor(sym.quality, triad);
      if (quality != sym.quality) name = ChordSymbol(sym.root, quality).name;
    }
    bars.add(KeyedBar(chord: name, detected: raw, degree: degree));
  }
  final label = s.modeOnTonic(mode.nameAr, mode.nameEn, s.noteNames[root], mode.isMaqam);
  return KeyedSong(
    bars: bars,
    label: label,
    pcs: mode.pitchClassesFrom(root),
    mode: mode,
    keyChords: keyChordsOf(mode, root),
  );
}

const _numerals = ['I', 'II', 'III', 'IV', 'V', 'VI', 'VII'];

const _letters = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
const _naturalPc = [0, 2, 4, 5, 7, 9, 11];

/// The letter a pitch class is written with when it starts a scale. Sharps and flats are both
/// correct names for some of these; these are the spellings a guitar player reads.
const _rootLetter = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];

/// The seven notes of a mode from a root, spelled by letter rather than by pitch class.
///
/// A scale uses each letter once, so the accidentals follow from the letters: locrian on A is
/// A Bb C D Eb F G, not A A# C D D# F G. Writing every note with a sharp is correct in pitch and
/// wrong on paper — and the app is a reading tool.
List<String> spellMode(Mode mode, int root) {
  final rootName = _rootLetter[((root % 12) + 12) % 12];
  final rootLetterIndex = _letters.indexOf(rootName[0]);
  final out = <String>[];
  for (var i = 0; i < mode.semis.length; i++) {
    final letterIndex = (rootLetterIndex + i) % 7;
    final target = (root + mode.semis[i]) % 12;
    final natural = _naturalPc[letterIndex];
    final diff = (target - natural + 12) % 12;
    final letter = _letters[letterIndex];
    if (diff == 0) {
      out.add(letter);
    } else if (diff == 1) {
      // B# and E# are C and F on the neck
      out.add(switch ('$letter#') {
        'B#' => 'C',
        'E#' => 'F',
        final name => name,
      });
    } else if (diff == 11) {
      // Cb and Fb are correct and unreadable; a guitar player reads B and E
      out.add(switch ('${letter}b') {
        'Cb' => 'B',
        'Fb' => 'E',
        final name => name,
      });
    } else {
      // not a letter a scale can use (a quarter-tone mode, or a mode that skips a letter):
      // fall back to the plain pitch-class name rather than print a double accidental
      out.add(_sharpNames[target]);
    }
  }
  return out;
}

/// The seven chords stacked on the mode's own degrees, from the chosen tonic.
List<KeyChord> keyChordsOf(Mode mode, int root) {
  final out = <KeyChord>[];
  final names = spellMode(mode, root);
  for (var d = 1; d <= 7; d++) {
    final triad = mode.triadOn(d);
    if (triad == null) continue;
    final quality = switch (triad) { 'minor' => 'm', 'dim' => 'dim', 'aug' => 'aug', _ => '' };
    final numeral = switch (triad) {
      'minor' => _numerals[d - 1].toLowerCase(),
      'dim' => '${_numerals[d - 1].toLowerCase()}°',
      'aug' => '${_numerals[d - 1]}+',
      _ => _numerals[d - 1],
    };
    out.add(KeyChord(degree: d, chord: '${names[d - 1]}$quality', numeral: numeral));
  }
  return out;
}

/// The detected quality, corrected only where the scale disagrees about the triad.
///
/// A chord that already matches the scale keeps its exact name, extension and all — the override
/// must not relabel a Cmaj7 as C7 just because it looked at it. A chord the scale reads
/// differently takes the scale's triad, and keeps a seventh if it had one.
String _qualityFor(String detected, String? triad) {
  if (triad == null) return detected;
  final sym = ChordSymbol(0, detected);
  if (sym.isSus) return detected;
  final detectedMajor = !sym.isMinorish && !detected.startsWith('dim') && !detected.startsWith('aug');
  final detectedMinor = sym.isMinorish && !detected.startsWith('m7b5') && !detected.startsWith('dim');
  final agrees = (triad == 'major' && detectedMajor) ||
      (triad == 'minor' && detectedMinor) ||
      (triad == 'dim' && detected.startsWith('dim')) ||
      (triad == 'aug' && detected.startsWith('aug'));
  if (agrees) return detected;
  switch (triad) {
    case 'minor':
      return sym.hasSeventh ? 'm7' : 'm';
    case 'dim':
      return sym.hasSeventh ? 'm7b5' : 'dim';
    case 'aug':
      return 'aug';
    default:
      return sym.hasSeventh ? '7' : '';
  }
}
