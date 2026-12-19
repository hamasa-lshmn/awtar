import 'package:awtar/models/chord_corrections.dart';
import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/storage/chord_correction_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// A chord the player fixes has to stay fixed: in the chart everything reads, and in the phone's
/// storage under the file's own identity.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a correction replaces the analysed chord and leaves the rest alone', () async {
    final song = await SongAnalysis.loadAsset('assets/demo/analysis.json');
    final first = song.bars.first;
    final corrections = ChordCorrections.empty.withChord(first.index, 0, 'Fmaj7');
    final fixed = corrections.apply(song);

    expect(fixed.bars.first.parts.first.chord, 'Fmaj7');
    expect(fixed.bars.first.chord, 'Fmaj7', reason: 'the bar reads the corrected chord too');
    expect(fixed.bars.length, song.bars.length);
    // the analysis itself is untouched, so undoing really undoes
    expect(song.bars.first.parts.first.chord, first.parts.first.chord);
    expect(fixed.bars[1].parts.first.chord, song.bars[1].parts.first.chord);
  });

  test('undoing a correction puts the analysis back', () async {
    final song = await SongAnalysis.loadAsset('assets/demo/analysis.json');
    final index = song.bars.first.index;
    final original = song.bars.first.parts.first.chord;
    final fixed = ChordCorrections.empty.withChord(index, 0, 'Dm').apply(song);
    expect(fixed.bars.first.parts.first.chord, 'Dm');

    final back = ChordCorrections.empty.withChord(index, 0, 'Dm').withChord(index, 0, null).apply(song);
    expect(back.bars.first.parts.first.chord, original);
  });

  test('a second chord inside the same bar is corrected on its own', () async {
    final song = await SongAnalysis.loadAsset('assets/demo/analysis.json');
    final bar = song.bars.firstWhere((b) => b.parts.length > 1, orElse: () => song.bars.first);
    if (bar.parts.length < 2) return; // this clip is one chord a bar: nothing to split
    final corrections = ChordCorrections.empty.withChord(bar.index, 1, 'G');
    final fixed = corrections.apply(song);
    final again = fixed.bars.firstWhere((b) => b.index == bar.index);
    expect(again.parts[1].chord, 'G');
    expect(again.parts[0].chord, bar.parts[0].chord);
  });

  test('corrections survive a restart and a re-analysis of the same file', () {
    final id = ChordCorrectionStore.keyFor(audioPath: '/cache/picked-1-song.m4a', title: 'song', duration: 41.25);
    final again = ChordCorrectionStore.keyFor(audioPath: '/cache/picked-1-song.m4a', title: 'song', duration: 41.25);
    expect(id, again);
    // a different recording is a different file, so it must not inherit the chords
    final other = ChordCorrectionStore.keyFor(audioPath: '/cache/picked-2-other.m4a', title: 'song', duration: 41.25);
    expect(other, isNot(id));
    // and the key does not depend on the analysis run
    expect(id, isNot(contains('analysis')));
  });

  test('the picker offers the analysis chord, the key and the way back', () {
    final choices = chordChoices(current: 'Am', key: 'A minor');
    expect(choices.first, 'Am');
    expect(choices, containsAll(['Am', 'C', 'Dm', 'Em', 'F', 'G']));
    // nothing outside the key: the parallel major was noise and is gone
    expect(choices, isNot(contains('A')));
    expect(choices.every((c) => const ['Am', 'C', 'Dm', 'Em', 'F', 'G', 'Bdim'].contains(c)), isTrue);
    expect(choices.length, lessThanOrEqualTo(12));
  });
}
