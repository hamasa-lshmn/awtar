import 'dart:math' as math;
import 'dart:typed_data';

import 'package:awtar/analysis/pipeline.dart';
import 'package:flutter_test/flutter_test.dart';

/// Build a synthetic song: four bars of C, G, Am, F at 90 BPM, each beat a plucked strum of the
/// chord's triad. The correct answers are known, so the pipeline can be checked against them.
Float64List syntheticSong({double bpm = 90, int bars = 4}) {
  const rate = 22050;
  const chords = <String, List<int>>{
    'C': [0, 4, 7],
    'G': [7, 11, 2],
    'Am': [9, 0, 4],
    'F': [5, 9, 0],
  };
  final names = chords.keys.toList();
  final beat = 60 / bpm;
  final total = (beat * 4 * bars * rate).round() + rate;
  final out = Float64List(total);
  for (var bar = 0; bar < bars; bar++) {
    final chord = chords[names[bar % names.length]]!;
    for (var b = 0; b < 4; b++) {
      final start = ((bar * 4 + b) * beat * rate).round();
      for (final pc in chord) {
        final f0 = 261.63 * math.pow(2, (pc - 0) / 12);
        for (var k = 0; k < (beat * rate * 0.9).round() && start + k < total; k++) {
          final t = k / rate;
          var v = 0.0;
          for (var h = 1; h <= 4; h++) {
            v += math.sin(2 * math.pi * f0 * h * t) / (h * h);
          }
          out[start + k] += v * math.exp(-6 * t) * 0.25;
        }
      }
    }
  }
  return out;
}

void main() {
  test('finds the tempo of a synthetic 90 BPM song', () {
    final pcm = syntheticSong(bpm: 90);
    final result = Analyzer().analyse(pcm);
    expect(result.bpm, closeTo(90, 3), reason: 'got ${result.bpm}');
  });

  test('finds 120 BPM too, so it is not tuned to one number', () {
    final pcm = syntheticSong(bpm: 120);
    final result = Analyzer().analyse(pcm);
    expect(result.bpm, closeTo(120, 4), reason: 'got ${result.bpm}');
  });

  test('reads the right chords from the synthetic progression', () {
    final pcm = syntheticSong(bpm: 90, bars: 4);
    final result = Analyzer().analyse(pcm);
    expect(result.bars, isNotEmpty);
    final got = result.bars.map((b) => b.chord).toList();
    expect(got.length, greaterThanOrEqualTo(4), reason: 'bars: $got');
    var correct = 0;
    const expected = ['C', 'G', 'Am', 'F'];
    for (var i = 0; i < math.min(4, got.length); i++) {
      if (got[i] == expected[i]) correct++;
    }
    expect(correct, greaterThanOrEqualTo(3), reason: 'got $got');
  });

  test('names a key and gives every bar a confidence in 0..1', () {
    final result = Analyzer().analyse(syntheticSong());
    expect(['C major', 'A minor'], contains(result.keyName),
        reason: 'relative keys share the same notes; got ${result.keyName}');
    for (final b in result.bars) {
      expect(b.confidence, inInclusiveRange(0.0, 1.0));
      expect(b.end, greaterThan(b.start));
    }
  });

  test('decodes a 16-bit WAV and resamples it', () {
    // build a tiny WAV at 44100 Hz containing a 220 Hz tone
    const rate = 44100;
    const n = 4410;
    final bytes = BytesBuilder();
    void str(String s) => bytes.add(s.codeUnits);
    void u32(int v) => bytes.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);
    void u16(int v) => bytes.add([v & 0xFF, (v >> 8) & 0xFF]);
    str('RIFF');
    u32(36 + n * 2);
    str('WAVEfmt ');
    u32(16);
    u16(1);
    u16(1);
    u32(rate);
    u32(rate * 2);
    u16(2);
    u16(16);
    str('data');
    u32(n * 2);
    for (var i = 0; i < n; i++) {
      final v = (math.sin(2 * math.pi * 220 * i / rate) * 20000).round();
      u16(v & 0xFFFF);
    }
    final pcm = decodeWav(bytes.toBytes());
    expect(pcm, isNotNull);
    expect(pcm!.length, closeTo(n / 2, 10));
  });
}
