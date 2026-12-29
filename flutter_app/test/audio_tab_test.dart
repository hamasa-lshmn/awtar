import 'dart:math' as math;
import 'dart:typed_data';

import 'package:awtar/audio/chord_synth.dart';
import 'package:awtar/audio/tab_synth.dart';
import 'package:awtar/l10n/strings.dart';
import 'package:awtar/screens/audio_tab_screen.dart';
import 'package:awtar/tab/audio_tab_engine.dart';
import 'package:awtar/tab/audio_tab_fingering.dart';
import 'package:awtar/tab/audio_tab_polyphonic.dart';
import 'package:awtar/tab/tab.dart' as tablib;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Float64List _synthSequence(List<({double t, List<int> midis, double dur})> events) {
  const sr = 22050;
  final totalSec = events.last.t + events.last.dur + 0.3;
  final mix = Float64List((totalSec * sr).round());
  for (var i = 0; i < events.length; i++) {
    final ev = events[i];
    final off = (ev.t * sr).round();
    for (var j = 0; j < ev.midis.length; j++) {
      final hz = 440.0 * math.pow(2, (ev.midis[j] - 69) / 12.0).toDouble();
      final len = math.min(((ev.dur + 0.1) * sr).round(), mix.length - off);
      final p = ChordSynth.pluckSamples(hz, len, amp: 0.55 / ev.midis.length, seed: 17 + i * 13 + j);
      for (var k = 0; k < len; k++) {
        mix[off + k] += p[k];
      }
    }
  }
  return mix;
}

void main() {
  group('Audio-to-Tab DSP Engine (YIN, Polyphonic, Viterbi, Techniques, ASCII)', () {
    test('YIN monophonic transcriber accurately tracks a plucked guitar riff and splits repeated notes', () {
      // A2 (45), repeated A2 (45), C3 (48), D3 (50), E3 (52)
      final pcm = _synthSequence(const [
        (t: 0.08, midis: [45], dur: 0.32),
        (t: 0.48, midis: [45], dur: 0.32),
        (t: 0.88, midis: [48], dur: 0.32),
        (t: 1.28, midis: [50], dur: 0.32),
        (t: 1.68, midis: [52], dur: 0.45),
      ]);

      final tab = transcribeAudioToTab(
        pcm,
        options: const AudioTabOptions(
          mode: TabTranscriptionMode.melody,
          tuningId: 'guitar',
          position: TabPosition.open,
        ),
      );

      final midis = tab.notes.map((n) => n.midi).toList();
      expect(midis, containsAllInOrder([45, 45, 48, 50, 52]));
      // Open position keeps open A (string 4, fret 0) and low frets <= 4.
      expect(tab.notes.every((n) => n.fret <= 5), isTrue);
    });

    test('Polyphonic extractor recovers simultaneous chord/double-stop notes on distinct strings', () {
      // Two clean acoustic power-chord/dyad & triad strikes: A2+E3+A3 (45,52,57) and E2+B2+E3 (40,47,52)
      final pcm = _synthSequence(const [
        (t: 0.08, midis: [45, 52, 60], dur: 0.60), // Am: A2, E3, C4
        (t: 0.85, midis: [48, 55, 64], dur: 0.60), // C: C3, G3, E4
      ]);

      final tab = transcribeAudioToTab(
        pcm,
        options: const AudioTabOptions(
          mode: TabTranscriptionMode.polyphonic,
          tuningId: 'guitar',
          position: TabPosition.open,
          sensitivity: 0.65,
        ),
      );

      expect(tab.notes.length, greaterThanOrEqualTo(4));
      // Simultaneous notes must never collide on the same string.
      final firstSlice = tab.notes.where((n) => (n.start - tab.notes.first.start).abs() < 0.05).toList();
      expect(firstSlice.length, greaterThanOrEqualTo(2));
      expect(firstSlice.map((n) => n.stringIndex).toSet().length, firstSlice.length);
    });

    test('Viterbi optimizer respects Open vs High fretboard positions and Capo offsets', () {
      const notes = [
        RawTranscribedNote(start: 0.1, dur: 0.3, midi: 57, confidence: 1.0, onsetCertain: true), // A3
        RawTranscribedNote(start: 0.5, dur: 0.3, midi: 60, confidence: 1.0, onsetCertain: true), // C4
        RawTranscribedNote(start: 0.9, dur: 0.3, midi: 62, confidence: 1.0, onsetCertain: true), // D4
        RawTranscribedNote(start: 1.3, dur: 0.3, midi: 64, confidence: 1.0, onsetCertain: true), // E4
      ];
      final guitar = tablib.tunings['guitar']!;

      final openRes = optimizeTabFingering(
        notes,
        tuning: guitar,
        capo: 0,
        position: TabPosition.open,
      );
      final highRes = optimizeTabFingering(
        notes,
        tuning: guitar,
        capo: 0,
        position: TabPosition.high,
      );
      final capoRes = optimizeTabFingering(
        notes,
        tuning: guitar,
        capo: 2,
        position: TabPosition.open,
      );

      final openAvg = openRes.notes.map((n) => n.fret).reduce((a, b) => a + b) / openRes.notes.length;
      final highAvg = highRes.notes.map((n) => n.fret).reduce((a, b) => a + b) / highRes.notes.length;
      expect(openAvg, lessThan(4.0));
      expect(highAvg, greaterThan(6.0));
      // With capo 2, every placed note satisfies openString + capo + fret == midi!
      for (final n in capoRes.notes) {
        expect(guitar.strings[n.stringIndex] + 2 + n.fret, n.midi);
      }
    });

    test('Technique detector identifies hammer-ons, pull-offs, and slides and exports ASCII symbols', () {
      const raw = [
        AudioTabNote(start: 0.10, dur: 0.25, midi: 60, stringIndex: 2, fret: 5, onsetCertain: true),
        AudioTabNote(start: 0.35, dur: 0.25, midi: 62, stringIndex: 2, fret: 7, onsetCertain: false),
        AudioTabNote(start: 0.60, dur: 0.25, midi: 60, stringIndex: 2, fret: 5, onsetCertain: false),
        AudioTabNote(start: 0.85, dur: 0.30, midi: 65, stringIndex: 2, fret: 10, onsetCertain: false),
      ];
      final withTech = detectTabTechniques(raw);
      expect(withTech[1].technique, TabTechnique.hammerOn);
      expect(withTech[2].technique, TabTechnique.pullOff);
      expect(withTech[3].technique, TabTechnique.slideUp);

      final result = AudioTabResult(
        notes: withTech,
        bpm: 120,
        duration: 2.0,
        tuningId: 'guitar',
        capo: 0,
        mode: TabTranscriptionMode.melody,
        position: TabPosition.mid,
        unplacedCount: 0,
      );
      final ascii = renderAudioTabAscii(result);
      expect(ascii, contains('h7'));
      expect(ascii, contains('p5'));
      expect(ascii, contains('/10'));

      // Position cycling moves note 0 (midi 60 on G-string fret 5) to another valid string (e.g. B-string fret 1).
      final moved = result.cycleNotePosition(0);
      expect(moved.notes[0].midi, 60);
      expect(moved.notes[0].stringIndex, isNot(2));
    });

    test('Demo riff PCM + TabSynth render valid non-silent WAVs for both melody and polyphonic modes', () {
      for (final poly in const [false, true]) {
        final pcm = TabSynth.demoRiffPcm(polyphonic: poly);
        final tab = transcribeAudioToTab(
          pcm,
          options: AudioTabOptions(
            mode: poly ? TabTranscriptionMode.polyphonic : TabTranscriptionMode.melody,
          ),
        );
        expect(tab.notes.length, greaterThanOrEqualTo(6));

        final wav = TabSynth.renderTabWav(tab, speed: 0.75);
        expect(wav.length, greaterThan(44 + 4000));
        // Valid RIFF/WAVE header
        expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
        expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      }
    });
  });

  group('AudioTabScreen widget tests (AR & EN)', () {
    for (final lang in const [AppLang.ar, AppLang.en]) {
      testWidgets('mounts cleanly, runs demo riff, switches to ASCII view ($lang)', (tester) async {
        final ctrl = LanguageController(lang);
        addTearDown(ctrl.dispose);

        await tester.pumpWidget(
          L10n(
            controller: ctrl,
            child: const MaterialApp(home: AudioTabScreen()),
          ),
        );
        await tester.pumpAndSettle();

        final s = ctrl.strings;
        expect(find.text(s.audioTabTitle), findsOneWidget);
        expect(find.text(s.audioTabRecord), findsOneWidget);
        expect(find.text(s.audioTabPickFile), findsOneWidget);
        expect(find.text(s.audioTabDemo), findsOneWidget);

        // Tap demo riff -> transcribes in background isolate and renders tab & playback bar!
        await tester.tap(find.text(s.audioTabDemo));
        await tester.pump();
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
          await tester.pump();
          if (find.text(s.audioTabPlayTab).evaluate().isNotEmpty) break;
        }
        await tester.pumpAndSettle();

        expect(find.text(s.audioTabPlayTab), findsOneWidget);
        expect(find.text(s.tabCopy), findsOneWidget);

        // Toggle to ASCII text view
        await tester.tap(find.text(s.audioTabViewAscii));
        await tester.pumpAndSettle();
        expect(find.textContaining('M1'), findsOneWidget);
      });
    }
  });
}
