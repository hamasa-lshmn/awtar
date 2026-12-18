import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/tab/capo.dart';

void main() {
  group('shape transposition', () {
    test('capo 0 leaves the chord alone', () {
      expect(shapeFor('F', 0), 'F');
      expect(shapeFor('Am', 0), 'Am');
    });

    test('a capo moves the shape down by its fret count', () {
      // F sounding, capo 3: play a D shape
      expect(shapeFor('F', 3), 'D');
      // C sounding, capo 2: play an A shape? C - 2 = A#; the open A shape is A, so capo 3 gives A
      expect(shapeFor('C', 3), 'A');
      expect(shapeFor('G', 3), 'E');
    });

    test('the quality travels with the root', () {
      expect(shapeFor('Am', 3), 'F#m');
      expect(shapeFor('Dm', 3), 'Bm');
      expect(shapeFor('G7', 3), 'E7');
    });

    test('the sounding chord is unchanged by the capo', () {
      const chords = ['F', 'Bb', 'C', 'Dm'];
      final suggestion = suggestCapoFor(chords);
      expect(suggestion.sounding, chords);
    });
  });

  group('capo suggestion', () {
    test('a song of barre chords gets a capo that opens it up', () {
      const chords = ['F', 'Bb', 'C', 'Dm', 'Gm', 'F'];
      final before = chords.where(needsBarre).length;
      final best = suggestCapoFor(chords);
      expect(best.capo, greaterThan(0));
      expect(best.barreCount, lessThan(before));
      // and the shapes it names are the ones the transposition gives
      expect(best.shapes, chords.map((c) => shapeFor(c, best.capo)).toList());
    });

    test('a song that is already open stays at capo 0', () {
      const chords = ['G', 'C', 'D', 'Em'];
      final best = suggestCapoFor(chords);
      expect(best.barreCount, 0);
      expect(best.capo, 0, reason: 'no need to move a song that is already open');
    });

    test('the suggestion never reports more barres than capo 0', () {
      const songs = [
        ['F', 'Bb', 'C'],
        ['E', 'A', 'B'],
        ['C#m', 'A', 'E', 'B'],
        ['Gm', 'Eb', 'Bb', 'F'],
      ];
      for (final song in songs) {
        final before = song.where(needsBarre).length;
        expect(suggestCapoFor(song).barreCount, lessThanOrEqualTo(before), reason: song.join(' '));
      }
    });
  });

  group('tab follows the capo', () {
    test('fret numbers are measured from the capo', () {
      // a barre F shape at fret 1 with a capo at 1 becomes an open E shape
      expect(fretsAboveCapo([1, 1, 2, 3, 3, 1], 1), [0, 0, 1, 2, 2, 0]);
    });

    test('capo 0 leaves the frets alone', () {
      expect(fretsAboveCapo([0, 1, 0, 2, 3, null], 0), [0, 1, 0, 2, 3, null]);
    });

    test('a shape that would fall behind the capo is dropped, not moved', () {
      expect(fretsAboveCapo([1, 1, 2, 3, 3, 1], 5), [null, null, null, null, null, null]);
    });
  });
}
