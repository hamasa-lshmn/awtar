import 'package:awtar/theory/scales.dart';
import 'package:flutter_test/flutter_test.dart';

/// A scale is spelled by letter, not by the nearest sharp: the pitch can be right while the name
/// is wrong, and the name is what he reads.
void main() {
  Scale byId(String id) => scales.firstWhere((s) => s.id == id);

  test('C harmonic minor is C D E flat F G A flat B', () {
    expect(spelledNotesAr(byId('harmonic'), 0), ['دو', 'ري', 'مي♭', 'فا', 'صول', 'لا♭', 'سي']);
    expect(spelledDegrees(byId('harmonic'), 0).map((d) => d.$2).toList(),
        ['C', 'D', 'Eb', 'F', 'G', 'Ab', 'B']);
  });

  test('C melodic minor is C D E flat F G A B', () {
    expect(spelledDegrees(byId('melodic'), 0).map((d) => d.$2).toList(),
        ['C', 'D', 'Eb', 'F', 'G', 'A', 'B']);
  });

  test('every degree keeps its own letter, in order, from any root', () {
    for (final s in scales) {
      for (var root = 0; root < 12; root++) {
        final degrees = spelledDegrees(s, root);
        final letters = degrees.map((d) => d.$2.substring(0, 1)).toList();
        for (var i = 1; i < letters.length; i++) {
          expect(letters[i], isNot(letters[i - 1]), reason: '${s.id} on $root: $letters');
        }
      }
    }
  });

  test('the pitches themselves did not move', () {
    // the spelling changed; the semitones must not have
    expect(byId('harmonic').pitchClassesFrom(0), [0, 2, 3, 5, 7, 8, 11]);
    expect(byId('melodic').pitchClassesFrom(0), [0, 2, 3, 5, 7, 9, 11]);
    expect(byId('major').pitchClassesFrom(0), [0, 2, 4, 5, 7, 9, 11]);
  });

  test('the pattern reads as the steps, one letter each', () {
    expect(byId('major').patternAr, 'ك ك ن ك ك ك ن');
    expect(byId('harmonic').patternAr, 'ك ن ك ك ن 3 ن');
  });
}
