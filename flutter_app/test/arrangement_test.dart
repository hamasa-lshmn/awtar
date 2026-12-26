import 'dart:convert';

import 'package:awtar/arrange/arrangement.dart';
import 'package:awtar/l10n/strings.dart';
import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/widgets/fretboard.dart' show kVoiceings;
import 'package:flutter_test/flutter_test.dart';

SongAnalysis demo() => SongAnalysis.fromJson(jsonDecode('''
{
  "id": "demo", "title": "ديمو", "duration": 23.3, "bpm": 90.5,
  "tempoStable": true, "tempoConfidence": 0.7,
  "beats": [0.0, 0.66, 1.32, 1.99, 2.65, 3.31, 3.98, 4.64],
  "bars": [
    {"index": 1, "start": 0.0, "end": 2.65, "chord": "C", "confidence": 0.66},
    {"index": 2, "start": 2.65, "end": 5.31, "chord": "G", "confidence": 0.51},
    {"index": 3, "start": 5.31, "end": 7.96, "chord": "Am", "confidence": 0.59},
    {"index": 4, "start": 7.96, "end": 10.62, "chord": "F", "confidence": 0.57}
  ],
  "key": {"name": "C major", "confidence": "medium", "scaleNotes": ["C","D","E","F","G","A","B"]},
  "sections": [{"label": "A", "start": 0.0, "end": 10.62}],
  "maqam": [{"ar": "عجم", "en": "Ajam", "tonic": "C", "score": 0.94}],
  "note": "test"
}
''') as Map<String, dynamic>);

void main() {
  group('music helpers', () {
    test('chord tones and qualities', () {
      expect(chordTones('C'), [0, 4, 7]);
      expect(chordTones('Am'), [9, 0, 4]);
      expect(chordTones('G7'), [7, 11, 2, 5]);
      expect(chordTones('Fmaj7'), [5, 9, 0, 4]);
    });

    test('scale pitch classes for major and minor', () {
      expect(scalePitchClasses('C major'), [0, 2, 4, 5, 7, 9, 11]);
      expect(scalePitchClasses('A minor'), [9, 11, 0, 2, 4, 5, 7]);
    });

    test('capo suggestion never makes the shapes harder', () {
      final song = demo();
      int openShapes(int capo) =>
          song.bars.where((b) => kVoiceings.containsKey(shapeNameFor(b.chord, capo))).length;
      final best = suggestCapo(song.bars);
      expect(best, inInclusiveRange(0, 7));
      expect(openShapes(best), greaterThanOrEqualTo(openShapes(0)));
      for (var c = 0; c <= 7; c++) {
        expect(openShapes(best), greaterThanOrEqualTo(openShapes(c)));
      }
    });
  });

  group('parts are playable and honest', () {
    final song = demo();
    final arrangement = ArrangementBuilder(song: song).build(Instrument.values.toSet());

    test('every instrument gets a part, labelled as a suggestion', () {
      expect(arrangement.parts.length, Instrument.values.length);
      for (final p in arrangement.parts) {
        expect(p.isSuggested, isTrue);
        expect(p.notes.first, contains('اقتراح'));
        expect(p.events, isNotEmpty, reason: p.instrument.name);
      }
    });

    test('bass plays the chord root on the first beat of every bar', () {
      final bass = arrangement.parts.firstWhere((p) => p.instrument == Instrument.bass);
      for (final b in song.bars) {
        final first = bass.events.firstWhere((e) => e.start == b.start);
        final pc = first.midi.first % 12;
        expect(pc, chordTones(b.chord).first, reason: 'bar ${b.index} ${b.chord}');
        expect(first.midi.first, inInclusiveRange(28, 43), reason: 'bass register');
      }
    });

    test('bass walks into the next chord by a step', () {
      final bass = arrangement.parts.firstWhere((p) => p.instrument == Instrument.bass);
      for (var i = 0; i < song.bars.length; i++) {
        final b = song.bars[i];
        final next = song.bars[(i + 1) % song.bars.length];
        final approach = bass.events.where((e) => e.start > b.start + 1 && e.start < b.end).last;
        final nextRoot = chordTones(next.chord).first;
        final approachPc = approach.midi.first % 12;
        final distance = (approachPc - nextRoot).abs();
        expect(distance == 1 || distance == 2 || distance == 11, isTrue,
            reason: 'approach $approachPc into $nextRoot');
      }
    });

    test('keyboard pad stays above the guitar rhythm register', () {
      final kb = arrangement.parts.firstWhere((p) => p.instrument == Instrument.keyboard);
      final guitar = arrangement.parts.firstWhere((p) => p.instrument == Instrument.rhythmGuitar);
      final kbLow = kb.events.map((e) => e.midi.first).reduce((a, b) => a < b ? a : b);
      final guitarHigh = guitar.events.map((e) => e.midi.last).reduce((a, b) => a > b ? a : b);
      expect(kbLow, greaterThanOrEqualTo(60));
      expect(kbLow, greaterThanOrEqualTo(guitarHigh - 12), reason: 'no register collision');
    });

    test('guitar voicings are real shapes within reach', () {
      final guitar = arrangement.parts.firstWhere((p) => p.instrument == Instrument.rhythmGuitar);
      for (final e in guitar.events) {
        expect(e.midi.length, greaterThanOrEqualTo(2));
        for (final m in e.midi) {
          expect(m, inInclusiveRange(40, 88), reason: 'playable pitch');
        }
      }
      expect(guitar.capo, isNotNull);
    });

    test('oud stays inside its range', () {
      final oud = arrangement.parts.firstWhere((p) => p.instrument == Instrument.oud);
      for (final e in oud.events) {
        for (final m in e.midi) {
          expect(m, inInclusiveRange(36, 72));
        }
      }
    });

    test('percussion has a kick on every downbeat', () {
      final perc = arrangement.parts.firstWhere((p) => p.instrument == Instrument.percussion);
      for (final b in song.bars) {
        final kicks = perc.events.where((e) => e.label == 'kick' && e.start == b.start);
        expect(kicks.length, 1, reason: 'bar ${b.index}');
      }
    });

    test('vocals say the melody is unknown instead of inventing one', () {
      final vox = arrangement.parts.firstWhere((p) => p.instrument == Instrument.vocals);
      expect(vox.notes.join(' '), contains('اللحن مش معروف'));
      expect(vox.events.every((e) => e.midi.isEmpty), isTrue);
    });

    test('lead without a melody admits it and stays in the scale', () {
      final lead = arrangement.parts.firstWhere((p) => p.instrument == Instrument.leadGuitar);
      expect(lead.notes.join(' '), contains('اللحن مش معروف'));
      final scale = scalePitchClasses(song.key);
      for (final e in lead.events) {
        expect(e.source, 'derived');
        expect(scale.contains(e.midi.first % 12), isTrue, reason: '${e.midi.first} in C major');
      }
    });

    test('lead uses the transcribed melody when it exists', () {
      final melody = [
        const PartEvent(start: 0.0, dur: 0.5, midi: [64], source: 'melody'),
        const PartEvent(start: 0.66, dur: 0.5, midi: [67], source: 'melody'),
        const PartEvent(start: 1.32, dur: 0.5, midi: [72], source: 'melody'),
      ];
      final withMelody = ArrangementBuilder(song: song, melody: melody).build({Instrument.leadGuitar, Instrument.vocals});
      final lead = withMelody.parts.firstWhere((p) => p.instrument == Instrument.leadGuitar);
      expect(lead.events.length, melody.length);
      expect(lead.events.every((e) => e.source == 'melody'), isTrue);
      expect(lead.events.map((e) => e.midi.first).toList(), [64, 67, 72]);
      final vox = withMelody.parts.firstWhere((p) => p.instrument == Instrument.vocals);
      expect(vox.notes.join(' '), isNot(contains('اللحن مش معروف')));
    });
  });

  test('prints the demo arrangement so it can be read', () {
    final song = demo();
    final arrangement = ArrangementBuilder(song: song).build(Instrument.values.toSet());
    final buffer = StringBuffer();
    buffer.writeln('=== ${song.title} · ${song.bpm.toStringAsFixed(0)} BPM · ${song.key} ===');
    for (final p in arrangement.parts) {
      buffer.writeln('\n-- ${p.instrument.name} (${p.instrument.label(const StringsAr())}) capo=${p.capo ?? '-'} events=${p.events.length}');
      for (final n in p.notes) {
        buffer.writeln('   · $n');
      }
      final head = p.events.take(6).map((e) {
        final t = e.start.toStringAsFixed(2);
        final notes = e.midi.isEmpty ? (e.label ?? '-') : e.midi.join('/');
        return '@$t:$notes';
      }).join('  ');
      buffer.writeln('   $head ...');
    }
    // ignore: avoid_print
    print(buffer.toString());
  });
}
