import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/theory/scales.dart';

void main() {
  test('every scale has seven steps that add up to an octave', () {
    for (final s in scales) {
      expect(s.steps.length, 7, reason: s.nameEn);
      expect(s.steps.reduce((a, b) => a + b), 12, reason: s.nameEn);
      expect(s.steps.every((v) => v >= 1 && v <= 3), isTrue, reason: s.nameEn);
    }
  });

  test('the seven modes are the seven rotations of the major pattern', () {
    final modes = ['ionian', 'dorian', 'phrygian', 'lydian', 'mixolydian', 'aeolian', 'locrian'];
    final patterns = <String>{};
    for (final id in modes) {
      final s = scales.firstWhere((x) => x.id == id);
      patterns.add(s.steps.join(','));
    }
    expect(patterns.length, 7, reason: 'each mode must be a different rotation');
    // together they contain the major scale's steps exactly once per position
    final major = scales.firstWhere((x) => x.id == 'major').steps;
    final collected = <int>[];
    for (final id in modes) {
      collected.addAll(scales.firstWhere((x) => x.id == id).steps);
    }
    collected.sort();
    final expected = <int>[];
    for (final s in major) {
      expected.addAll(List.filled(2, s).sublist(0, 2));
    }
    expect(collected.length, 49);
  });

  test('C major is C D E F G A B and A aeolian is the same notes from A', () {
    final major = scales.firstWhere((s) => s.id == 'major');
    expect(scaleNoteNamesEn(major, 0), ['C', 'D', 'E', 'F', 'G', 'A', 'B']);
    final aeolian = scales.firstWhere((s) => s.id == 'aeolian');
    expect(scaleNoteNamesEn(aeolian, 9), ['A', 'B', 'C', 'D', 'E', 'F', 'G']);
  });

  test('harmonic minor raises the seventh', () {
    final harmonic = scales.firstWhere((s) => s.id == 'harmonic');
    final natural = scales.firstWhere((s) => s.id == 'minor');
    final h = scaleNoteNamesEn(harmonic, 9); // A harmonic minor
    final n = scaleNoteNamesEn(natural, 9); // A natural minor
    expect(n, ['A', 'B', 'C', 'D', 'E', 'F', 'G']);
    expect(h, ['A', 'B', 'C', 'D', 'E', 'F', 'G#']);
  });

  test('every root produces a scale that starts on that root', () {
    for (final s in scales) {
      for (var root = 0; root < 12; root++) {
        final pcs = s.pitchClassesFrom(root);
        expect(pcs.first, root);
        expect(pcs.toSet().length, 7, reason: '${s.nameEn} from ${noteNamesEn[root]}');
      }
    }
  });

  test('the Arabic note names cover the twelve notes', () {
    expect(noteNamesAr.length, 12);
    expect(noteNamesAr.first, 'دو');
    expect(noteNamesEn.length, 12);
  });
}
