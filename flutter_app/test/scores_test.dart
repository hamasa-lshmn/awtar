import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/tab/score_parser.dart';
import 'package:awtar/tab/tab.dart';

/// The converter on real scores it did not invent. Both files are CC0 (see test/scores/README.md):
/// piano-vocal Schubert songs, which is the hard case for a guitar — plenty of notes outside the
/// instrument's range, and the converter has to say so rather than move them silently.
void main() {
  ParsedScore load(String name) {
    final file = File('test/scores/$name');
    expect(file.existsSync(), isTrue, reason: 'missing test score $name');
    return parseScore(bytes: file.readAsBytesSync(), fileName: name);
  }

  group('Das Wandern (Schubert, D.795 no. 1)', () {
    test('parses with the right shape', () {
      final score = load('schubert_das_wandern.musicxml');
      expect(score.partName, 'Pianoforte');
      expect(score.notes.length, greaterThan(200));
      expect(score.bpm, closeTo(100, 1));
      // every note is a real pitch in the MIDI range
      for (final n in score.notes) {
        expect(n.midi, inInclusiveRange(21, 108));
        expect(n.dur, greaterThan(0));
      }
    });

    test('tabs onto the guitar and reports what does not fit', () {
      final score = load('schubert_das_wandern.musicxml');
      final tab = buildTab(score.notes, 'guitar', bpm: score.bpm);
      // 20 measures of 2/4 = 40 beats = 10 four-beat tab bars once <backup> aligns both staves.
      expect(tab.bars, greaterThanOrEqualTo(10));
      expect(tab.noteCount, greaterThan(150));
      // a piano part will not fit entirely on a guitar: some notes must be reported, not dropped
      expect(tab.unplaced.length, greaterThan(0));
      expect(tab.noteCount + tab.unplaced.length, greaterThanOrEqualTo(score.notes.length - 5));
    });

    test('every placed note is playable', () {
      final score = load('schubert_das_wandern.musicxml');
      final tab = buildTab(score.notes, 'guitar', bpm: score.bpm);
      for (final cell in tab.grid) {
        if (cell == null) continue;
        for (final n in cell) {
          if (n.hold) continue;
          expect(n.fret, inInclusiveRange(0, tab.tuning.maxFret));
          expect(n.stringIndex, inInclusiveRange(0, tab.tuning.strings.length - 1));
        }
      }
    });

    test('the exported text is the band format', () {
      final score = load('schubert_das_wandern.musicxml');
      final text = renderTabText(buildTab(score.notes, 'guitar', bpm: score.bpm));
      final lines = text.split('\n');
      expect(lines.length, 7);
      expect(lines.first.trimLeft().startsWith('|M1'), isTrue);
      expect(lines[1].startsWith('e'), isTrue);
      expect(lines[2].startsWith('B'), isTrue);
      expect(lines[6].startsWith('E'), isTrue);
      // six lines, every one the same length
      final lengths = lines.skip(1).map((l) => l.length).toSet();
      expect(lengths.length, 1, reason: 'all string lines must be the same width');
    });
  });

  group('Ungeduld (Schubert, D.795 no. 7)', () {
    test('a longer, busier score still parses and tabs', () {
      final score = load('schubert_ungeduld.musicxml');
      expect(score.notes.length, greaterThan(400));
      final tab = buildTab(score.notes, 'guitar', bpm: score.bpm);
      // 28 measures of 3/4 = 84 beats = 21 four-beat tab bars once <backup> aligns grand-staff voices.
      expect(tab.bars, greaterThanOrEqualTo(20));
      expect(tab.noteCount, greaterThan(400));
    });

    test('the oud tuning places different notes than the guitar', () {
      final score = load('schubert_ungeduld.musicxml');
      final guitar = buildTab(score.notes, 'guitar', bpm: score.bpm);
      final oud = buildTab(score.notes, 'oud', bpm: score.bpm);
      expect(oud.tuning.labels, ['C', 'G', 'D', 'A', 'F', 'C']);
      expect(oud.noteCount, isNot(guitar.noteCount));
    });
  });
}
