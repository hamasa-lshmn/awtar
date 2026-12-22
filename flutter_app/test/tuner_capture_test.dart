import 'dart:math' as math;
import 'dart:typed_data';

import 'package:awtar/audio/pitch_window.dart';
import 'package:flutter_test/flutter_test.dart';

/// A continuous tone, one chunk at a time: the phase carries across chunks, the way a real
/// recording does. A fixture that restarts the phase every chunk invents a click at the chunk rate
/// and measures that instead of the string.
class Tone {
  Tone(this.hz, {this.amp = 12000});
  final double hz;
  final double amp;
  int _n = 0;

  Int16List next(int samples) {
    final out = Int16List(samples);
    for (var i = 0; i < samples; i++) {
      out[i] = (amp * math.sin(2 * math.pi * hz * _n++ / 44100)).round();
    }
    return out;
  }
}

/// The defect the phone found: the recorder hands over chunks smaller than the window it was
/// judging, and every chunk was dropped, so the tuner listened and never heard. These run the
/// same capture and the same estimator the tuner runs.
void main() {
  test('chunks smaller than the old per-chunk minimum still make a window', () {
    final capture = CaptureWindow();
    final tone = Tone(110);
    final chunk = tone.next(1792); // 3584 bytes: the size that used to be thrown away
    Int16List? window;
    for (var i = 0; i < 4 && window == null; i++) {
      window = capture.add(chunk);
    }
    expect(window, isNotNull);
    expect(window!.length, 4096);
  });

  test('the window that comes out of small chunks measures the pitch', () {
    final capture = CaptureWindow();
    final tone = Tone(110);
    Int16List? window;
    for (var i = 0; i < 4 && window == null; i++) {
      window = capture.add(tone.next(1792));
    }
    final hz = estimatePitch(window!, 44100);
    expect(hz, isNotNull);
    expect(hz!, closeTo(110, 1.0));
  });

  test('the six open strings read at their own frequencies', () {
    for (final hz in [82.41, 110.0, 146.83, 196.0, 246.94, 329.63]) {
      final capture = CaptureWindow();
      final tone = Tone(hz);
      Int16List? window;
      for (var i = 0; i < 4 && window == null; i++) {
        window = capture.add(tone.next(1792));
      }
      final heard = estimatePitch(window!, 44100);
      expect(heard, isNotNull, reason: '$hz Hz was not heard');
      expect(heard!, closeTo(hz, hz * 0.01), reason: '$hz Hz read as $heard');
    }
  });

  test('silence reads as no pitch rather than a note', () {
    final capture = CaptureWindow();
    Int16List? window;
    for (var i = 0; i < 4 && window == null; i++) {
      window = capture.add(Int16List(1792));
    }
    expect(estimatePitch(window!, 44100), isNull);
  });
}
