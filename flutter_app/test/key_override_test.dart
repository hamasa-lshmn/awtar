import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/screens/key_sheet.dart';
import 'package:awtar/theory/keys.dart';
import 'package:awtar/theory/scales.dart';

/// The key and maqam override: what it changes, what it deliberately leaves alone, and what the
/// player sees before they apply it.
void main() {
  Mode scaleMode(String id) => Mode.fromScale(scales.firstWhere((s) => s.id == id));

  Map<String, Mode> maqamModes() {
    final raw = File('assets/data/maqamat.json').readAsStringSync();
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    return {for (final m in list) m['id'] as String: Mode.fromMaqam(m)};
  }

  group('reading a chart in a key', () {
    test('the analysis key is parsed into a root and a mode', () {
      final c = DetectedKey.parse('C major');
      expect(c.root, 0);
      expect(c.modeId, 'major');
      final a = DetectedKey.parse('A minor');
      expect(a.root, 9);
      expect(a.modeId, 'minor');
    });

    test('the same chords read in the relative minor are not renamed', () {
      final keyed = applyKey(['C', 'Am', 'F', 'G'], scaleMode('minor'), 9);
      expect(keyed.bars.map((b) => b.chord), ['C', 'Am', 'F', 'G']);
      expect(keyed.bars.map((b) => b.degree), [3, 1, 6, 7]);
      expect(keyed.label, startsWith('لا ماينور'));
      expect(keyed.changedCount, 0);
    });

    test('a chord outside the mode keeps its name and gets no degree', () {
      final keyed = applyKey(['F#', 'C#m'], scaleMode('major'), 0);
      expect(keyed.bars[0].chord, 'F#');
      expect(keyed.bars[0].degree, isNull);
      expect(keyed.bars[1].chord, 'C#m');
    });

    test('a flat spelling is written back exactly as it came in', () {
      final keyed = applyKey(['Eb', 'Bb'], scaleMode('major'), 3, correct: true);
      expect(keyed.bars.map((b) => b.chord), ['Eb', 'Bb']);
    });

    test('the correction renames only the bars the scale reads differently', () {
      final plain = applyKey(['C', 'E', 'Am', 'F'], scaleMode('minor'), 9);
      expect(plain.bars[1].chord, 'E');
      final corrected = applyKey(['C', 'E', 'Am', 'F'], scaleMode('minor'), 9, correct: true);
      expect(corrected.bars[1].chord, 'Em');
      expect(corrected.changedCount, 1);
      expect(corrected.bars[0].chord, 'C');
    });

    test('the correction keeps an extension the scale agrees with', () {
      final keyed = applyKey(['Cmaj7', 'Am7'], scaleMode('major'), 0, correct: true);
      expect(keyed.bars.map((b) => b.chord), ['Cmaj7', 'Am7']);
    });

    test('the key owns seven chords with numerals to read', () {
      final a = applyKey([], scaleMode('minor'), 9);
      expect(a.keyChords.map((c) => c.chord), ['Am', 'Bdim', 'C', 'Dm', 'Em', 'F', 'G']);
      expect(a.keyChords.map((c) => c.numeral), ['i', 'ii°', 'III', 'iv', 'v', 'VI', 'VII']);
      final c = applyKey([], scaleMode('major'), 0);
      expect(c.keyChords.map((c) => c.chord), ['C', 'Dm', 'Em', 'F', 'G', 'Am', 'Bdim']);
    });
  });

  group('maqam', () {
    test('a maqam gives degrees and a label, and never invents triads', () {
      final hijaz = maqamModes()['hijaz']!;
      final keyed = applyKey(['D', 'Eb', 'F#', 'Gm'], hijaz, 2, correct: true);
      expect(keyed.bars.map((b) => b.chord), ['D', 'Eb', 'F#', 'Gm']);
      expect(keyed.bars.map((b) => b.degree), [1, 2, 3, 4]);
      expect(keyed.keyChords, isEmpty);
      expect(keyed.mode.canCorrect, isFalse);
      expect(keyed.label, contains(hijaz.nameAr));
    });

    test('the quarter-tone maqamat are the ones that need the frequency synth', () {
      final modes = maqamModes().values;
      expect(modes.where((m) => m.isQuarterTone), isNotEmpty);
      for (final m in modes) {
        expect(m.pitchClassesFrom(0).toSet().length, 7, reason: m.nameEn);
      }
    });
  });

  group('persistence', () {
    test('an override survives json, including the correction flag', () {
      const o = KeyOverride(root: 9, modeId: 'hijaz', correct: true);
      final back = KeyOverride.fromJson(jsonDecode(jsonEncode(o.toJson())) as Map<String, dynamic>)!;
      expect(back, o);
      expect(back.correct, isTrue);
    });

    test('a broken record is refused rather than guessed at', () {
      expect(KeyOverride.fromJson({'root': 'x', 'modeId': 'major'}), isNull);
      expect(KeyOverride.fromJson(null), isNull);
    });
  });

  group('the sheet', () {
    testWidgets('shows the effect before it is applied, then returns the choice', (tester) async {
      KeyChoice? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showKeySheet(
                    context,
                    detected: DetectedKey.parse('C major'),
                    chords: const ['C', 'Am', 'F', 'G'],
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('المفتاح والمقام'), findsOneWidget);
      // the analysis' own key, and the four bars it is about to re-read
      expect(find.textContaining('التحليل قال دو ماچور'), findsOneWidget);
      // the key's own chords are on screen: C major's Dm is one of them
      expect(find.text('Dm'), findsOneWidget);

      // read it in A minor instead
      await tester.tap(find.text('لا'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('ماينور طبيعي'));
      await tester.tap(find.text('ماينور طبيعي'));
      await tester.pumpAndSettle();

      // every bar of C Am F G belongs to A minor, so the sheet says four of four
      expect(find.textContaining('4 من 4'), findsOneWidget);
      expect(find.text('لا ماينور طبيعي'), findsOneWidget);

      await tester.tap(find.text('طبّق'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.override!.root, 9);
      expect(result!.override!.modeId, 'minor');
      expect(result!.override!.correct, isFalse);
    });
  });
}
