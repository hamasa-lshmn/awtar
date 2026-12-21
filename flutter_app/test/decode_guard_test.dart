// The guards between the phone's decoder and the analyser, run on the kinds of file a player
// actually picks: silence, an empty buffer, a fraction of a second, and a real take.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../lib/analysis/decode_guard.dart';

Float32List tone(int samples, {double amplitude = 0.3, int rate = 22050}) {
  final out = Float32List(samples);
  for (var i = 0; i < samples; i++) {
    out[i] = amplitude * math.sin(2 * math.pi * 220 * i / rate);
  }
  return out;
}

void main() {
  test('an empty buffer says the file has no sound', () {
    final problem = checkDecoded(Float32List(0));
    expect(problem, isNotNull);
    expect(problem!.title, 'الملف فاضي');
  });

  test('silence says the file is silent and what to try instead', () {
    final problem = checkDecoded(Float32List(22050 * 5));
    expect(problem, isNotNull);
    expect(problem!.title, 'الملف طلع ساكت');
    expect(problem.hint.contains('MP3'), isTrue);
    // no sample value or stack trace in the sentence the player reads
    expect(problem.hint.contains('0.0000'), isFalse);
  });

  test('a fraction of a second says how short it is', () {
    final problem = checkDecoded(tone(8820));
    expect(problem, isNotNull);
    expect(problem!.title, 'الملف قصير أوي');
    expect(problem.hint.contains('0.40'), isTrue);
  });

  test('a real take passes', () {
    expect(checkDecoded(tone(22050 * 3)), isNull);
  });

  test(
      'a quiet but real take passes: the threshold is 0.004, not silence at any level',
      () {
    expect(checkDecoded(tone(22050 * 3, amplitude: 0.01)), isNull);
  });

  test('a format is named the way a player reads it, not as a MIME type', () {
    expect(friendlyFormat('audio/mpeg'), 'MP3');
    expect(friendlyFormat('audio/mp4a-latm'), 'M4A');
    expect(friendlyFormat('audio/x-wav'), 'WAV');
    expect(friendlyFormat('audio/ogg'), 'OGG');
    expect(friendlyFormat('audio/x-ms-wma'), 'WMA');
    expect(friendlyFormat('audio/x-ms-wma').contains('/'), isFalse);
  });
}
