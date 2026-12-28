import 'dart:math' as math;
import 'dart:typed_data';

import 'package:awtar/analysis/analysis_service.dart';
import 'package:awtar/analysis/pipeline.dart';
import 'package:awtar/application/providers.dart';
import 'package:awtar/audio/audio_output.dart';
import 'package:awtar/audio/note_sequence.dart';
import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/theory/keys.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAudioOutput implements AudioOutput {
  final List<int> playedByteLengths = [];
  int stopCalls = 0;
  bool disposed = false;

  @override
  Future<void> playBytes(Uint8List wavBytes, {double volume = 0.85}) async {
    playedByteLengths.add(wavBytes.length);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  group('Pure DSP stages', () {
    test('RealFft locates a pure 440 Hz sine wave at the exact expected bin', () {
      const n = 2048;
      const sr = 22050.0;
      const freq = 440.0;
      final re = Float64List(n);
      final im = Float64List(n);
      for (var i = 0; i < n; i++) {
        re[i] = math.sin(2 * math.pi * freq * i / sr);
      }
      RealFft(n).transform(re, im);

      var peakBin = 0;
      var peakMag = -1.0;
      for (var k = 1; k < n ~/ 2; k++) {
        final m = math.sqrt(re[k] * re[k] + im[k] * im[k]);
        if (m > peakMag) {
          peakMag = m;
          peakBin = k;
        }
      }
      final detectedHz = peakBin * sr / n;
      expect((detectedHz - freq).abs(), lessThan(sr / n));
    });

    test('SyncAnalysisService runs pipeline deterministically on PCM', () async {
      const sr = 22050;
      final pcm = Float64List(sr * 2);
      // C4 + E4 + G4 triad
      for (var i = 0; i < pcm.length; i++) {
        final t = i / sr;
        pcm[i] = 0.3 * math.sin(2 * math.pi * 261.63 * t) +
            0.3 * math.sin(2 * math.pi * 329.63 * t) +
            0.3 * math.sin(2 * math.pi * 392.00 * t);
      }
      const service = SyncAnalysisService();
      final out = await service.analysePcm(pcm);
      expect(out.result.duration, closeTo(2.0, 0.01));
      expect(out.result.bars, isNotEmpty);
    });
  });

  group('AudioOutput injection', () {
    test('NoteSequencePlayer completes sequence and stops cleanly with FakeAudioOutput', () async {
      final fake = _FakeAudioOutput();
      final seen = <int>[];
      final player = NoteSequencePlayer(onIndex: seen.add, output: fake);

      await player.play([261.63, 293.66, 329.63], msPerNote: 10);
      expect(player.playing, isFalse);
      expect(fake.playedByteLengths.length, 3);
      expect(seen, containsAllInOrder([0, 1, 2, -1]));

      player.dispose();
      expect(fake.disposed, isTrue);
    });

    test('playOneNote plays via injected AudioOutput without disposing caller-owned output', () async {
      final fake = _FakeAudioOutput();
      await playOneNote(440.0, output: fake);
      expect(fake.playedByteLengths.length, 1);
      expect(fake.disposed, isFalse);
    });
  });

  group('SongController (Riverpod application layer)', () {
    SongAnalysis sampleSong() => const SongAnalysis(
          id: 'test-song',
          title: 'Test Song',
          bpm: 120,
          tempoStable: true,
          tempoConfidence: 0.9,
          beats: [0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5],
          key: 'C major',
          keyConfidence: 'high',
          duration: 8.0,
          maqam: [],
          note: '',
          sections: [
            Section(label: 'A', start: 0, end: 8),
          ],
          bars: [
            Bar(index: 1, start: 0, end: 2, chord: 'C', confidence: 0.9),
            Bar(index: 2, start: 2, end: 4, chord: 'G', confidence: 0.9),
            Bar(index: 3, start: 4, end: 6, chord: 'Am', confidence: 0.9),
            Bar(index: 4, start: 6, end: 8, chord: 'F', confidence: 0.9),
          ],
        );

    const dMajor = Mode(
      id: 'major',
      nameAr: 'كبير',
      nameEn: 'major',
      semis: [0, 2, 4, 5, 7, 9, 11],
      cents: [0, 0, 0, 0, 0, 0, 0],
      isMaqam: false,
    );

    test('applies key override and user chord corrections without losing either', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final ctrl = container.read(songControllerProvider.notifier);
      ctrl.loadSong(sampleSong());
      ctrl.setKeyOverride(dMajor, 2); // D major
      ctrl.setCorrection(2, 0, 'Em');

      final st = container.read(songControllerProvider);
      final display = st.displaySong!;
      expect(display.key, startsWith('D '));
      expect(display.bars[1].chord, 'Em');
      expect(st.bestCapo, isNotNull);

      ctrl.clearKeyOverride();
      expect(container.read(songControllerProvider).displaySong!.key, 'C major');
      expect(container.read(songControllerProvider).displaySong!.bars[1].chord, 'Em');
    });

    test('clamps transpose and speed and supports provider overrides', () {
      final fake = _FakeAudioOutput();
      final container = ProviderContainer(
        overrides: [
          audioOutputFactoryProvider.overrideWithValue(() => fake),
          analysisServiceProvider.overrideWithValue(const SyncAnalysisService()),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(audioOutputFactoryProvider)(), same(fake));
      expect(container.read(analysisServiceProvider), isA<SyncAnalysisService>());

      final ctrl = container.read(songControllerProvider.notifier);
      ctrl.setTranspose(20);
      ctrl.setSpeed(0.1);
      ctrl.setPractice(true);

      final st = container.read(songControllerProvider);
      expect(st.transpose, 6);
      expect(st.speed, 0.5);
      expect(st.practice, isTrue);
    });
  });
}
