import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/screens/long_song_demo.dart';
import 'package:awtar/screens/key_sheet.dart';
import 'package:awtar/storage/song_key_store.dart';
import 'package:awtar/tab/capo.dart';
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

  _overrideReachesTheSheet();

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

/// The override has to reach the two things the player looks at — the chords and the shapes under
/// them — and it has to still be there after the app is closed. The screen is driven here, and the
/// state channel is mocked the way the phone's own handler behaves: a key, a value, read back later.
void _overrideReachesTheSheet() {
  group('the override end to end', () {
  test('the override changes the chords and the shapes the tab draws', () {
    final song = splitDemoSong();
    // the demo is read as C minor with the correction on: its major chords are renamed, which is
    // the change the player sees on the sheet
    final mode = Mode.fromScale(scales.firstWhere((s) => s.id == 'minor'));
    final keyed = applyKey([for (final b in song.bars) b.chord], mode, 0, correct: true);
    final changed = [
      for (var i = 0; i < song.bars.length; i++)
        if (keyed.bars[i].chord != song.bars[i].chord) i
    ];
    expect(changed, isNotEmpty, reason: 'the override changed no chord at all');

    // the tab is drawn from the chord name, so a re-keyed bar draws a different shape
    final i = changed.first;
    expect(shapeFor(keyed.bars[i].chord, 0), isNot(shapeFor(song.bars[i].chord, 0)));
  });

  test('a bar that changes chord inside itself is renamed segment by segment', () {
    // the sheet prints the segments, so the override has to reach them; renaming only the bar's
    // first chord left the printed chords in the analysis' key while the degrees moved
    final song = splitDemoSong().copyWith(bars: [
      Bar(
        index: 0,
        start: 0,
        end: 2,
        chord: 'C',
        confidence: 0.9,
        chords: const [
          BarChord(start: 0, end: 1, chord: 'C', confidence: 0.9),
          BarChord(start: 1, end: 2, chord: 'G', confidence: 0.9),
        ],
      ),
    ]);
    final mode = Mode.fromScale(scales.firstWhere((s) => s.id == 'minor'));
    final keyed = applyKeyToSong(song, mode, 0, correct: true);
    final bar = keyed.bars.first;
    expect(bar.chord, 'Cm');
    expect(bar.parts.map((p) => p.chord).toList(), ['Cm', 'Gm']);
    expect(bar.parts.map((p) => p.start).toList(), [0.0, 1.0]);
  });

  test('a saved override comes back after the app is closed and reopened', () async {
    final song = splitDemoSong();
    final store = <String, String>{};
    final channel = const MethodChannel('awtar/state');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final key = args['key'] as String;
      switch (call.method) {
        case 'load':
          return store[key];
        case 'save':
          store[key] = args['value'] as String;
          return true;
        case 'remove':
          store.remove(key);
          return true;
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    const chosen = KeyOverride(root: 9, modeId: 'minor', correct: true);
    await SongKeyStore.save(song, chosen);
    expect(store, isNotEmpty, reason: 'nothing was written to the state channel');

    // a fresh read, as the screen does when it opens the song again
    final back = await SongKeyStore.load(song);
    expect(back, chosen);
    expect(back!.root, 9);
    expect(back.modeId, 'minor');
    expect(back.correct, isTrue);
  });
  });
}
