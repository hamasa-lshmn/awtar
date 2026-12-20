import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/screens/long_song_demo.dart';
import 'package:awtar/screens/song_screen.dart';

/// The sheet is laid out at the width its busiest bar needs, not at an equal share of the screen.
/// A bar that holds four chords (or a bar that changes chord inside itself) keeps the same minimum
/// width wherever it sits in the row, including at the end, and the row scrolls when the total is
/// wider than the phone.
void main() {
  const phone = 390.0;

  SongAnalysis withBusiestLast() {
    const barSeconds = 2.4;
    final bars = <Bar>[
      for (var i = 0; i < 7; i++)
        Bar(
            index: i + 1,
            start: i * barSeconds,
            end: (i + 1) * barSeconds,
            chord: 'C',
            confidence: 0.9),
      Bar(
        index: 8,
        start: 7 * barSeconds,
        end: 8 * barSeconds,
        chord: 'Am',
        confidence: 0.9,
        chords: [
          for (var k = 0; k < 4; k++)
            BarChord(
                start: 7 * barSeconds + k * barSeconds / 4,
                end: 7 * barSeconds + (k + 1) * barSeconds / 4,
                chord: 'Am7',
                confidence: 0.8),
        ],
      ),
    ];
    return SongAnalysis(
      id: 'busiest-last',
      title: 'آخر بار',
      duration: 8 * barSeconds,
      bpm: 100,
      tempoStable: true,
      tempoConfidence: 0.9,
      beats: [for (var i = 0; i < 32; i++) i * barSeconds / 4],
      bars: bars,
      key: 'C major',
      keyConfidence: 'high',
      sections: const [],
      maqam: const [],
      note: 'قياس',
    );
  }

  test('a bar of four quarter chords is fitted by cutting bars per row, not by squeezing', () {
    // three bars to the row and a smaller type is enough for four short chords, so the sheet stays
    // exactly the screen width and nothing scrolls
    expect(SheetPainter.contentWidth(phone, splitDemoSong(), 0), phone);
    // on a screen that is already wide enough the sheet is not widened further either
    expect(SheetPainter.contentWidth(2000, splitDemoSong(), 0), 2000);
  });

  test('the last bar of a row is fitted by the sheet type size, not cut off', () {
    // a bar of four Am7 at the end of the row: the sheet shrinks its type until that bar fits its
    // cell, so the sheet stays the screen's width and nothing runs past either edge
    final w = SheetPainter.contentWidth(phone, withBusiestLast(), 0);
    expect(w, phone);
    // and the type it lands on really does fit the cell
    final perRow = SheetPainter.perRowFor(withBusiestLast(), phone, 0);
    final slot = (phone - 2 * 22) / perRow;
    expect(SheetPainter.widestNeed(withBusiestLast(), 0, 11), lessThanOrEqualTo(slot - 6));
    expect(perRow, lessThan(4));
  });

  test('a bar that cannot be read at the smallest type is the only case that scrolls', () {
    const barSeconds = 2.4;
    final song = SongAnalysis(
      id: 'too-wide',
      title: 'ستة كوردات',
      duration: 4 * barSeconds,
      bpm: 100,
      tempoStable: true,
      tempoConfidence: 0.9,
      beats: [for (var i = 0; i < 16; i++) i * barSeconds / 4],
      bars: [
        Bar(
          index: 1,
          start: 0,
          end: barSeconds,
          chord: 'C#maj7',
          confidence: 0.9,
          chords: [
            for (var k = 0; k < 6; k++)
              BarChord(
                  start: k * barSeconds / 6,
                  end: (k + 1) * barSeconds / 6,
                  chord: 'C#maj7',
                  confidence: 0.9),
          ],
        ),
      ],
      key: 'C major',
      keyConfidence: 'high',
      sections: const [],
      maqam: const [],
      note: 'قياس',
    );
    expect(SheetPainter.contentWidth(phone, song, 0), greaterThan(phone));
  });

  test('a plain one-chord-a-bar song keeps exactly the screen width', () {
    expect(SheetPainter.contentWidth(phone, longDemoSong(), 0), phone);
  });
}
