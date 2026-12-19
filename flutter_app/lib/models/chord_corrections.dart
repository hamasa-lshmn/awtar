import '../arrange/arrangement.dart' show pitchClass, scalePitchClasses;
import '../models/song_analysis.dart';

const _names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

/// The chords the player changed by hand, one per bar segment.
///
/// The analysis is a guess and the player is the one holding the instrument, so a chord he corrects
/// has to stick: this is the whole set for one file, written to the phone's own storage under the
/// file's identity, and applied to the chart before anything reads it, so the sheet, the band parts
/// and the export all see the same chords.
class ChordCorrections {
  const ChordCorrections(this.byBar);

  static const empty = ChordCorrections(<String, String>{});

  /// 'bar:part' -> the chord the player chose.
  final Map<String, String> byBar;

  bool get isEmpty => byBar.isEmpty;

  String? at(int bar, int part) => byBar['$bar:$part'];

  bool isCorrected(int bar, int part) => byBar.containsKey('$bar:$part');

  /// The bars with at least one corrected chord, so the sheet can draw them differently.
  Set<int> get correctedBars => {
        for (final key in byBar.keys) int.tryParse(key.split(':').first) ?? -1,
      }..remove(-1);

  /// This set with one chord changed, or with the change taken back when [chord] is null.
  ChordCorrections withChord(int bar, int part, String? chord) {
    final next = Map<String, String>.from(byBar);
    final key = '$bar:$part';
    if (chord == null) {
      next.remove(key);
    } else {
      next[key] = chord;
    }
    return ChordCorrections(next);
  }

  /// The chart with the player's chords in place of the analysis' guesses. A bar whose only chord
  /// was corrected carries the new name everywhere, so nothing downstream reads the old one.
  SongAnalysis apply(SongAnalysis song) {
    if (byBar.isEmpty) return song;
    final bars = <Bar>[];
    for (final bar in song.bars) {
      final parts = bar.parts;
      final changed = <BarChord>[];
      var any = false;
      for (var i = 0; i < parts.length; i++) {
        final replacement = at(bar.index, i);
        if (replacement == null) {
          changed.add(parts[i]);
        } else {
          any = true;
          changed.add(BarChord(
            start: parts[i].start,
            end: parts[i].end,
            chord: replacement,
            confidence: parts[i].confidence,
          ));
        }
      }
      bars.add(any
          ? bar.copyWith(chord: changed.first.chord, chords: bar.chords == null && changed.length == 1 ? null : changed)
          : bar);
    }
    return song.copyWith(bars: bars);
  }

  Map<String, dynamic> toJson() => {'chords': byBar};

  static ChordCorrections fromJson(Map<String, dynamic> json) {
    final raw = json['chords'];
    if (raw is! Map) return empty;
    return ChordCorrections({
      for (final entry in raw.entries) '${entry.key}': '${entry.value}',
    });
  }
}

/// The chords worth offering for a bar: the analysis' own reading first, then the diatonic set of
/// the key, then the parallel major or minor of the chord that is there. Nothing exotic: a picker
/// the player has to read is worse than one he can hit.
List<String> chordChoices({required String current, required String key, int limit = 12}) {
  final out = <String>[];
  void add(String chord) {
    if (chord.isEmpty || out.contains(chord)) return;
    out.add(chord);
  }

  add(current);

  final degrees = scalePitchClasses(key);
  final minor = key.toLowerCase().contains('minor');
  const majorQualities = ['', 'm', 'm', '', '', 'm', 'dim'];
  const minorQualities = ['m', 'dim', '', 'm', 'm', '', ''];
  final qualities = minor ? minorQualities : majorQualities;
  for (var i = 0; i < degrees.length && i < qualities.length; i++) {
    add('${_names[degrees[i]]}${qualities[i]}');
  }

  // the same root, the other way: a major chord read as minor and back again
  final root = pitchClass(current);
  final isMinor = current.contains('m') && !current.contains('maj');
  add('${_names[root]}${isMinor ? '' : 'm'}');

  return out.take(limit).toList();
}
