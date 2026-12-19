import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/audio/melody.dart';

/// The melody transcriber on signals with known pitches.
Float64List tone(double hz, double seconds, {double amp = 0.3, int sampleRate = 22050}) {
  final n = (seconds * sampleRate).round();
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    final t = i / sampleRate;
    final env = math.min(1.0, t / 0.01) * math.exp(-2.0 * t);
    out[i] = amp * env * math.sin(2 * math.pi * hz * t);
  }
  return out;
}

void main() {
  test('a four note line comes back as those four notes', () {
    final parts = <Float64List>[];
    const notes = [69, 72, 76, 69]; // A4 C5 E5 A4
    for (final m in notes) {
      parts.add(tone(440.0 * math.pow(2, (m - 69) / 12.0).toDouble(), 0.4));
      parts.add(Float64List(2205)); // 0.1 s of silence between notes
    }
    final total = parts.fold<int>(0, (a, b) => a + b.length);
    final pcm = Float64List(total);
    var at = 0;
    for (final p in parts) {
      pcm.setRange(at, at + p.length, p);
      at += p.length;
    }

    final found = transcribeMelody(pcm);
    expect(found.map((n) => n.midi).toList(), notes);
    for (final n in found) {
      expect(n.dur, greaterThan(0.2), reason: 'note ${n.midi} lasted ${n.dur}');
      expect(n.cents.abs(), lessThan(25), reason: 'note ${n.midi} was ${n.cents} cents off');
    }
  });

  test('a quarter tone above A is reported as A, and how far off', () {
    final pcm = tone(440.0 * math.pow(2, 47 / 1200).toDouble(), 0.6);
    final found = transcribeMelody(pcm);
    expect(found, isNotEmpty);
    expect(found.first.midi, 69);
    expect(found.first.cents, closeTo(47, 12));
  });

  test('silence transcribes to nothing', () {
    expect(transcribeMelody(Float64List(22050)), isEmpty);
  });

  test('the line keeps its timing: the third note starts where it was played', () {
    final pcm = Float64List(22050);
    final a = tone(440.0, 0.3);
    final b = tone(523.25, 0.3);
    pcm.setRange(0, a.length, a);
    pcm.setRange(11025, 11025 + b.length, b);
    final found = transcribeMelody(pcm);
    expect(found.length, 2);
    expect(found[1].start, closeTo(0.5, 0.08));
  });
}
