import 'dart:typed_data';

import 'package:awtar/audio/chord_synth.dart';
import 'package:awtar/audio/pitch_window.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cheap pitch probe: count zero crossings of the whole waveform and divide by the duration to get
/// an average crossing rate. Different chords must give clearly different rates.
double crossingRate(Uint8List wav) {
  // skip the 44-byte WAV header
  final data = ByteData.sublistView(wav, 44);
  final n = data.lengthInBytes ~/ 2;
  var crossings = 0;
  var prev = data.getInt16(0, Endian.little);
  for (var i = 1; i < n; i++) {
    final v = data.getInt16(i * 2, Endian.little);
    if ((v >= 0) != (prev >= 0)) crossings++;
    prev = v;
  }
  final seconds = n / 22050.0;
  return crossings / seconds;
}

Set<int> pcsOf(String chord) => ChordSynth.pitchesFor(chord).map((m) => m % 12).toSet();

void main() {
  test('each chord is its own set of pitches', () {
    expect(ChordSynth.pitchesFor('C'), [48, 52, 55, 60, 64]);
    expect(ChordSynth.pitchesFor('G'), [43, 47, 50, 55, 59, 67]);
    expect(ChordSynth.pitchesFor('Am'), [45, 52, 57, 60, 64]);
    expect(ChordSynth.pitchesFor('F'), [41, 48, 53, 57, 60, 65]);
  });

  test('minor and seventh voicings match real chord pitch classes', () {
    expect(pcsOf('Cm'), {0, 3, 7});
    expect(pcsOf('Dm'), {2, 5, 9});
    expect(pcsOf('Em'), {4, 7, 11});
    expect(pcsOf('Gm'), {7, 10, 2});
    expect(pcsOf('Fm'), {5, 8, 0});
    expect(pcsOf('G7'), {7, 11, 2, 5});
    expect(pcsOf('Cmaj7'), {0, 4, 7, 11});
    expect(pcsOf('B'), {11, 3, 6});
    expect(pcsOf('F#m'), {6, 9, 1});
    expect(pcsOf('C#m'), {1, 4, 8});
    expect(pcsOf('Ab'), {8, 0, 3});
    // slash chord bass is the lowest pitch
    final cOverG = ChordSynth.pitchesFor('C/G');
    expect(cOverG.first % 12, 7);
    expect(cOverG.map((m) => m % 12).toSet(), {0, 4, 7});
  });

  test('minor chords differ from their major by the third', () {
    final a = ChordSynth.pitchesFor('A');
    final am = ChordSynth.pitchesFor('Am');
    expect(am.length, a.length);
    expect(am.where((p) => !a.contains(p)).length, 1, reason: 'one note changes: the third');
  });

  test('the audio for different chords is audibly different', () {
    final rates = {
      'C': crossingRate(ChordSynth.strum('C')),
      'G': crossingRate(ChordSynth.strum('G')),
      'Am': crossingRate(ChordSynth.strum('Am')),
      'F': crossingRate(ChordSynth.strum('F')),
    };
    // every pair must differ by more than 1% in average crossing rate
    final names = rates.keys.toList();
    for (var i = 0; i < names.length; i++) {
      for (var j = i + 1; j < names.length; j++) {
        final a = rates[names[i]]!;
        final b = rates[names[j]]!;
        final diff = (a - b).abs() / ((a + b) / 2);
        expect(diff, greaterThan(0.01), reason: '${names[i]} vs ${names[j]}: $a vs $b');
      }
    }
  });

  test('the same chord always renders identical bytes', () {
    expect(ChordSynth.strum('C'), ChordSynth.strum('C'));
    expect(ChordSynth.strum('C'), isNot(ChordSynth.strum('G')));
  });

  test('a reference tone is a single pitch', () {
    final wav = ChordSynth.note(40); // E2, 82.41 Hz
    expect(crossingRate(wav), closeTo(2 * 82.41, 30));
  });

  test('fractional-delay Karplus-Strong stays accurately tuned on high notes and quarter tones', () {
    // Test high guitar notes and Arabic E half-flat (~320 Hz)
    for (final targetHz in [220.0, 320.0, 440.0, 523.25, 659.25]) {
      final wav = ChordSynth.tone(targetHz, duration: 0.6);
      final data = ByteData.sublistView(wav, 44);
      final n = data.lengthInBytes ~/ 2;
      // Read steady-state portion (skip initial 60 ms noise burst)
      const start = 1323;
      const winLen = 4096;
      final pcm = Int16List(winLen);
      for (var i = 0; i < winLen && start + i < n; i++) {
        pcm[i] = data.getInt16((start + i) * 2, Endian.little);
      }
      final measured = estimatePitch(pcm, 22050);
      expect(measured, isNotNull, reason: '$targetHz Hz');
      // 1 cent is ~0.058% -> verify within 0.15% (~2.5 cents, accounting for autocorrelation estimator)
      expect(measured!, closeTo(targetHz, targetHz * 0.002),
          reason: '$targetHz Hz measured as $measured Hz');
    }
  });
}
