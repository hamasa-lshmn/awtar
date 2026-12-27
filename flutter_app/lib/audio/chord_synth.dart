import 'dart:math' as math;
import 'dart:typed_data';

import '../theory/chord_voicings.dart';

/// Synthesised chord audio.
///
/// A chord is a strummed voicing of its own notes, built from the same plucked-string model as the
/// launch plucks: each string is a decaying harmonic series at its real pitch, the strings start a
/// few milliseconds apart like a hand crossing them, and the low strings ring longer. Nothing is
/// sampled, so C, G, Am and F are genuinely different sounds because they are different pitches.
class ChordSynth {
  static const int _sampleRate = 22050;

  /// MIDI pitches for a chord name, low to high, from real playable guitar voicings (open shapes
  /// and movable E/A-shape barres, including slash chords).
  static List<int> pitchesFor(String chord, {List<int> openMidi = kStandardOpenMidi}) {
    final frets = voicingForChord(chord);
    final out = <int>[];
    for (var s = 0; s < 6 && s < openMidi.length; s++) {
      final fret = frets[s];
      if (fret == null) continue;
      out.add(openMidi[s] + fret);
    }
    out.sort();
    return out;
  }

  /// A strummed chord as WAV bytes: `duration` seconds, one pluck per string, 18 ms apart.
  static Uint8List strum(String chord, {double duration = 1.6, int baseMidi = 0}) {
    final pitches = pitchesFor(chord);
    if (pitches.isEmpty) return silence(duration);
    return strumPitches(pitches, duration: duration, strumGap: 0.018);
  }

  /// Mixes an arbitrary list of MIDI pitches into ONE strummed WAV buffer so simultaneous chord
  /// notes ring together without interrupting each other on a single audio player.
  static Uint8List strumPitches(
    List<int> midis, {
    double duration = 1.6,
    double strumGap = 0.022,
  }) {
    if (midis.isEmpty) return silence(duration);
    final sorted = [...midis]..sort();
    final n = (_sampleRate * duration).round();
    final mix = Float64List(n);
    final gain = 0.24 * math.min(1.0, 5.0 / sorted.length);
    for (var i = 0; i < sorted.length; i++) {
      final midi = sorted[i];
      final f0 = 440.0 * math.pow(2, (midi - 69) / 12.0).toDouble();
      final offset = (i * strumGap * _sampleRate).round();
      // Low strings (i == 0) have a lower decay constant so they ring longer than high strings.
      final decay = 1.8 + i * 0.45;
      for (var k = 0; k + offset < n; k++) {
        final t = k / _sampleRate;
        var v = 0.0;
        for (var h = 1; h <= 6; h++) {
          v += math.sin(2 * math.pi * f0 * h * t + h * 0.7) / (h * h * 1.6);
        }
        final attack = math.min(1.0, t / 0.004);
        mix[k + offset] += v * math.exp(-decay * t) * attack * gain;
      }
    }
    return _toWav(mix);
  }

  /// One plucked string at a frequency in hertz. Maqam degrees are not all on the equal-tempered
  /// grid — a half-flat is roughly 50 cents off a semitone — so the synth takes a frequency, and
  /// [note] is the equal-tempered convenience wrapper.
  ///
  /// Karplus-Strong with Jaffe-Smith 1st-order allpass fractional delay compensating for both the
  /// non-integer period and the 0.5-sample phase delay of the two-point averaging filter, so high
  /// notes and Arabic quarter-tones stay tuned within <1 cent.
  static Float64List _pluck(double hz, int n, {double amp = 0.5, double brightness = 0.5}) {
    final mix = Float64List(n);
    if (hz <= 0 || n <= 0) return mix;
    final exactPeriod = _sampleRate / hz;
    if (exactPeriod < 4.0) return mix;

    // Two-point averaging filter adds 0.5 samples of delay; integer ring buffer + 1st-order
    // allpass supply the rest. Keep fractional delta in [0.1, 1.1) so |c| stays well below 1.
    var delayLen = (exactPeriod - 0.5).floor();
    var delta = exactPeriod - 0.5 - delayLen;
    if (delta < 0.1 && delayLen > 2) {
      delayLen -= 1;
      delta += 1.0;
    }
    if (delayLen < 2) return mix;

    final w0 = 2.0 * math.pi * hz / _sampleRate;
    final sinDen = math.sin(0.5 * (1.0 + delta) * w0);
    final c = sinDen.abs() > 1e-12
        ? (math.sin(0.5 * (1.0 - delta) * w0) / sinDen).clamp(-0.95, 0.95)
        : ((1.0 - delta) / (1.0 + delta)).clamp(-0.95, 0.95);

    final line = Float64List(delayLen);
    final rnd = math.Random(7);
    // Zero-mean initial pluck noise so DC offset never biases the string or pitch detectors.
    var mean = 0.0;
    for (var i = 0; i < delayLen; i++) {
      final v = (rnd.nextDouble() * 2 - 1) * (1 - brightness * i / delayLen);
      line[i] = v;
      mean += v;
    }
    mean /= delayLen;
    for (var i = 0; i < delayLen; i++) {
      line[i] -= mean;
    }

    var idx = 0;
    var prevRaw = line[delayLen - 1];
    var apPrevIn = 0.0;
    var apPrevOut = 0.0;
    const damping = 0.996;
    for (var k = 0; k < n; k++) {
      final cur = line[idx];
      final lp = 0.5 * (cur + prevRaw) * damping;
      final apOut = c * lp + apPrevIn - c * apPrevOut;
      apPrevIn = lp;
      apPrevOut = apOut;
      line[idx] = apOut;
      prevRaw = cur;
      idx++;
      if (idx == delayLen) idx = 0;
      mix[k] = cur * amp;
    }
    if (apPrevOut.isNaN) return Float64List(n);
    return mix;
  }

  static Uint8List tone(double hz, {double duration = 1.2, double amp = 0.5}) {
    final n = (_sampleRate * duration).round();
    return _toWav(_pluck(hz, n, amp: amp));
  }

  /// One steady tone at a MIDI pitch, for the tuner's reference tone. Deliberately not a pluck: a
  /// string's attack is broadband, and a tone you tune against should sit on one pitch from the
  /// first moment. The ear training's notes are plucks, because there the sound is the question.
  static Uint8List note(int midi, {double duration = 1.2}) {
    final n = (_sampleRate * duration).round();
    final f0 = 440.0 * math.pow(2, (midi - 69) / 12.0).toDouble();
    final mix = Float64List(n);
    for (var k = 0; k < n; k++) {
      final t = k / _sampleRate;
      var v = 0.0;
      for (var h = 1; h <= 5; h++) {
        v += math.sin(2 * math.pi * f0 * h * t) / (h * h);
      }
      mix[k] = v * math.exp(-2.8 * t) * math.min(1.0, t / 0.005) * 0.5;
    }
    return _toWav(mix);
  }

  static Uint8List silence(double duration) => _toWav(Float64List((_sampleRate * duration).round()));

  static Uint8List _toWav(Float64List samples) {
    final n = samples.length;
    final out = Uint8List(44 + n * 2);
    final bd = ByteData.sublistView(out);
    // 'RIFF'
    out.setAll(0, const [0x52, 0x49, 0x46, 0x46]);
    bd.setUint32(4, 36 + n * 2, Endian.little);
    // 'WAVEfmt '
    out.setAll(8, const [0x57, 0x41, 0x56, 0x45, 0x66, 0x6D, 0x74, 0x20]);
    bd.setUint32(16, 16, Endian.little);
    bd.setUint16(20, 1, Endian.little);
    bd.setUint16(22, 1, Endian.little);
    bd.setUint32(24, _sampleRate, Endian.little);
    bd.setUint32(28, _sampleRate * 2, Endian.little);
    bd.setUint16(32, 2, Endian.little);
    bd.setUint16(34, 16, Endian.little);
    // 'data'
    out.setAll(36, const [0x64, 0x61, 0x74, 0x61]);
    bd.setUint32(40, n * 2, Endian.little);
    for (var i = 0; i < n; i++) {
      bd.setInt16(44 + i * 2, (samples[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
    }
    return out;
  }
}
