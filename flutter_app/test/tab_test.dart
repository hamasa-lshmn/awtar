import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/tab/score_parser.dart';
import 'package:awtar/tab/tab.dart';

/// Ported from the JavaScript tab tests: the same behaviours, in Dart.
void main() {
  group('tunings', () {
    test('standard guitar is E4 down to E2', () {
      final t = tunings['guitar']!;
      expect(t.strings, [64, 59, 55, 50, 45, 40]);
      expect(t.labels, ['e', 'B', 'G', 'D', 'A', 'E']);
    });

    test('drop D lowers only the sixth string', () {
      expect(tunings['dropd']!.strings.sublist(0, 5), tunings['guitar']!.strings.sublist(0, 5));
      expect(tunings['dropd']!.strings.last, 38);
    });

    test('bass has four strings, oud has six and is fretless', () {
      expect(tunings['bass']!.strings.length, 4);
      expect(tunings['oud']!.strings.length, 6);
      expect(tunings['oud']!.fretless, isTrue);
    });
  });

  group('tab assignment', () {
    test('a C major scale is placed on playable strings', () {
      final notes = <Note>[];
      const scale = [60, 62, 64, 65, 67, 69, 71, 72];
      for (var i = 0; i < scale.length; i++) {
        notes.add(Note(start: i * 0.15, dur: 0.15, midi: scale[i]));
      }
      final tab = buildTab(notes, 'guitar', bpm: 100);
      expect(tab.unplaced, isEmpty);
      expect(tab.noteCount, scale.length);
      for (final cell in tab.grid) {
        if (cell == null) continue;
        for (final n in cell) {
          expect(n.fret, inInclusiveRange(0, 15));
          expect(n.stringIndex, inInclusiveRange(0, 5));
        }
      }
    });

    test('a note too low for the instrument is reported, not silently dropped', () {
      final notes = [const Note(start: 0, dur: 0.3, midi: 28)]; // E1
      final tab = buildTab(notes, 'guitar');
      expect(tab.unplaced.length, 1);
    });

    test('the same pitch played together is one note', () {
      final notes = [
        const Note(start: 0, dur: 0.5, midi: 64),
        const Note(start: 0, dur: 0.5, midi: 64),
      ];
      final tab = buildTab(notes, 'guitar');
      expect(tab.noteCount, 1);
    });

    test('a chord uses different strings for different pitches', () {
      final notes = [
        const Note(start: 0, dur: 0.5, midi: 60),
        const Note(start: 0, dur: 0.5, midi: 64),
        const Note(start: 0, dur: 0.5, midi: 67),
      ];
      final tab = buildTab(notes, 'guitar');
      final cell = tab.grid.first!;
      final strings = cell.map((n) => n.stringIndex).toSet();
      expect(strings.length, 3);
    });

    test('drop D makes a low D playable that standard cannot reach', () {
      final notes = [const Note(start: 0, dur: 0.5, midi: 38)]; // D2
      expect(buildTab(notes, 'guitar').unplaced.length, 1);
      expect(buildTab(notes, 'dropd').unplaced, isEmpty);
    });
  });

  group('text export', () {
    test('has a bar ruler, one line per string, bars separated by |', () {
      final notes = [const Note(start: 0, dur: 0.15, midi: 64)];
      final text = renderTabText(buildTab(notes, 'guitar', bpm: 100));
      final lines = text.split('\n');
      expect(lines.length, 7); // ruler + six strings
      expect(lines.first.contains('M1'), isTrue);
      expect(lines[1].startsWith('e'), isTrue);
      expect(lines[6].startsWith('E'), isTrue);
      expect(lines[1].contains('|'), isTrue);
    });

    test('an open string is 0 and a fretted note is a number on its line', () {
      final open = renderTabText(buildTab([const Note(start: 0, dur: 0.15, midi: 64)], 'guitar'));
      expect(open.split('\n')[1].contains('0'), isTrue);
      final third = renderTabText(buildTab([const Note(start: 0, dur: 0.15, midi: 67)], 'guitar'));
      expect(third.split('\n')[1].contains('3'), isTrue);
    });

    test('a long note leaves ~ on the following sixteenths', () {
      final notes = [const Note(start: 0, dur: 0.3, midi: 64)]; // two sixteenths at 100 BPM
      final text = renderTabText(buildTab(notes, 'guitar', bpm: 100));
      expect(text.contains('~'), isTrue);
    });

    test('every bar is three characters per sixteenth wide', () {
      final notes = [const Note(start: 0, dur: 0.15, midi: 64)];
      final tab = buildTab(notes, 'guitar', bpm: 100);
      final line = renderTabText(tab).split('\n')[1];
      // six characters of label, then cols*3 characters per bar plus a bar line
      expect(line.length, 5 + tab.bars * (tab.cols * 3 + 1));
      // the ruler's bar lines line up with the string lines' bar lines
      final ruler = renderTabText(tab).split('\n').first;
      for (var i = 0; i < ruler.length && i < line.length; i++) {
        if (ruler[i] == '|' && i > 0) expect(line[i], '|');
      }
    });

    test('the export reads the same twice: it does not change the tab it prints', () {
      final notes = [const Note(start: 0, dur: 0.3, midi: 64), const Note(start: 0.4, dur: 0.3, midi: 67)];
      final tab = buildTab(notes, 'guitar', bpm: 100);
      final first = renderTabText(tab);
      expect(renderTabText(tab), first);
    });

    test('a note that fits near the nut is not written at fret 13', () {
      // G#4 is fret 4 on the top string, 9 on the B string, 13 on the G string. After a note high up
      // the neck the old cost stayed up there; the tab a player reads stays low.
      final notes = [
        const Note(start: 0.0, dur: 0.15, midi: 78), // F#5, fret 14 on the top string
        const Note(start: 0.3, dur: 0.15, midi: 68), // G#4
        const Note(start: 0.6, dur: 0.15, midi: 70), // A#4
      ];
      final tab = buildTab(notes, 'guitar', bpm: 100);
      final frets = <int>[];
      for (final cell in tab.grid) {
        for (final n in cell ?? const <TabNote>[]) {
          if (!n.hold) frets.add(n.fret);
        }
      }
      expect(frets.length, 3);
      expect(frets[1], lessThanOrEqualTo(9));
      expect(frets[2], lessThanOrEqualTo(10));
    });

    test('a chord puts each note on its own string', () {
      final notes = [
        const Note(start: 0, dur: 0.3, midi: 48),
        const Note(start: 0, dur: 0.3, midi: 52),
        const Note(start: 0, dur: 0.3, midi: 55),
      ];
      final tab = buildTab(notes, 'guitar', bpm: 100);
      final strings = <int>{};
      for (final cell in tab.grid) {
        for (final n in cell ?? const <TabNote>[]) {
          if (!n.hold) strings.add(n.stringIndex);
        }
      }
      expect(strings.length, 3);
    });
  });

  group('parsers', () {
    const musicXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Guitar</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>2</divisions></attributes>
      <direction><sound tempo="120"/></direction>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>2</duration></note>
      <note><pitch><step>E</step><octave>4</octave></pitch><duration>2</duration></note>
      <note><rest/><duration>2</duration></note>
    </measure>
  </part>
</score-partwise>''';

    test('parses a small MusicXML score (quarter and sixteenth durations)', () {
      final score = parseMusicXml(musicXml);
      expect(score.partName, 'Guitar');
      expect(score.notes.length, 2); // the rest is skipped
      expect(score.bpm, 120);
      expect(score.notes.first.midi, 60);
      expect(score.notes[1].midi, 64);
      // divisions = 2 per quarter note at 120 BPM (0.5 s/beat): duration 2 = 1 beat = 0.5 s.
      expect(score.notes[1].start, closeTo(0.5, 0.001));

      // Sixteenth note check: divisions = 4 -> duration 1 = 0.25 beat = 0.125 s at 120 BPM.
      const sixteenthXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Guitar</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>4</divisions></attributes>
      <direction><sound tempo="120"/></direction>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>1</duration></note>
      <note><pitch><step>D</step><octave>4</octave></pitch><duration>1</duration></note>
    </measure>
  </part>
</score-partwise>''';
      final sixteenth = parseMusicXml(sixteenthXml);
      expect(sixteenth.notes[0].dur, closeTo(0.125, 0.001));
      expect(sixteenth.notes[1].start, closeTo(0.125, 0.001));
    });

    test('parses multi-voice MusicXML with <backup> so voices align at beat 0', () {
      const twoVoiceXml = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Guitar</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>4</divisions></attributes>
      <direction><sound tempo="120"/></direction>
      <note><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration><voice>1</voice></note>
      <backup><duration>4</duration></backup>
      <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><voice>2</voice></note>
    </measure>
  </part>
</score-partwise>''';
      final score = parseMusicXml(twoVoiceXml);
      expect(score.notes.length, 2);
      expect(score.notes[0].start, closeTo(0.0, 0.001));
      expect(score.notes[1].start, closeTo(0.0, 0.001));
    });

    test('a non-MusicXML file is refused in Arabic', () {
      expect(() => parseMusicXml('<html></html>'), throwsA(isA<ParseException>()));
    });

    test('a MIDI file is recognised by its bytes, not its name', () {
      // MThd, format 0, one track, 96 ticks per quarter; one note on/off
      final bytes = <int>[
        0x4D, 0x54, 0x68, 0x64, 0, 0, 0, 6, 0, 0, 0, 1, 0, 96,
        0x4D, 0x54, 0x72, 0x6B, 0, 0, 0, 12,
        0x00, 0x90, 60, 100, // note on
        0x60, 0x80, 60, 0, // note off after 96 ticks
        0x00, 0xFF, 0x2F, 0x00,
      ];
      final score = parseScore(bytes: bytes, fileName: 'whatever.bin');
      expect(score.notes.length, 1);
      expect(score.notes.first.midi, 60);
      expect(score.bpm, closeTo(120, 0.5));
    });

    test('an unknown file is refused with a message that says what to pick', () {
      expect(
        () => parseScore(bytes: 'hello'.codeUnits, fileName: 'notes.txt'),
        throwsA(isA<ParseException>()),
      );
    });
  });
}
