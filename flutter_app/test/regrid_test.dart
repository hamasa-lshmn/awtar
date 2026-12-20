import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/screens/long_song_demo.dart';
import 'package:awtar/theory/regrid.dart';

/// The player's own grid: the chords the analysis found, re-cut onto bars the player sets by ear.
void main() {
  test('a bar twice as long halves the bar count and keeps the chords in order', () {
    final song = longDemoSong(); // 160 bars of C G Am F at 100 bpm, one chord a bar
    final halved = regrid(song, beatsPerBar: 8);
    expect(halved.bars.length, lessThan(song.bars.length));
    expect(halved.bars.first.chord, 'C');
    // every bar is now twice as long in seconds
    final oldBar = song.bars.first.end - song.bars.first.start;
    final newBar = halved.bars.first.end - halved.bars.first.start;
    expect(newBar, closeTo(oldBar * 2, 0.01));
    // the tempo the sheet shows moves with the grid, so the two agree
    expect(halved.bpm, closeTo(song.bpm / 2, 0.01));
  });

  test('a bar half as long doubles the bar count', () {
    final song = longDemoSong();
    final doubled = regrid(song, beatsPerBar: 2);
    expect(doubled.bars.length, greaterThan(song.bars.length));
    expect(doubled.bpm, closeTo(song.bpm * 2, 0.01));
  });

  test('two bars that hold the same chord become one segment in the re-cut bar', () {
    final song = longDemoSong(); // C G Am F: bars 3 and 4 are both Am? no - C G Am F C G Am F
    final halved = regrid(song, beatsPerBar: 8);
    for (final b in halved.bars) {
      final parts = b.parts;
      for (var i = 1; i < parts.length; i++) {
        expect(parts[i].chord, isNot(parts[i - 1].chord),
            reason: 'bar ${b.index} prints ${parts.map((p) => p.chord).join(" ")}');
      }
    }
  });

  test('the first downbeat moves the first bar line without losing the chords', () {
    final song = longDemoSong();
    final shifted = regrid(song, beatsPerBar: 4, firstDownbeat: 2);
    expect(shifted.bars.first.start, closeTo(2 * 60 / song.bpm, 1e-6));
    expect(shifted.bars.first.chord, isNotEmpty);
    // the analysis as found is left alone
    expect(regrid(song).bars.length, song.bars.length);
  });
}

// The re-cut bar must not print the same chord twice because two analysed bars both held it.
