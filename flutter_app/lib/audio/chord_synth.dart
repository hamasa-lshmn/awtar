import 'dart:math' as math;
import 'dart:typed_data';

import '../theory/chord_voicings.dart';

/// Synthesised acoustic guitar & oud audio using physical string modeling.
///
/// Each string is modeled via fractional-delay Karplus-Strong with a warm
/// low-pass-shaped pluck excitation, pick-position comb filtering, frequency-
/// compensated string damping, and a subtle acoustic body resonance filter so
/// notes and chords sound warm and organic rather than buzzy or electronic,
/// while staying tuned within <1 cent across all Arabic quarter-tones.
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

  /// A strummed chord as WAV bytes: `duration` seconds, physical-modeled strings strummed ~22 ms apart.
  static Uint8List strum(String chord, {double duration = 1.6, int baseMidi = 0}) {
    final pitches = pitchesFor(chord);
    if (pitches.isEmpty) return silence(duration);
    return strumPitches(pitches, duration: duration, strumGap: 0.022);
  }

  /// Mixes an arbitrary list of MIDI pitches into ONE strummed acoustic guitar WAV buffer so
  /// simultaneous chord notes ring together naturally without metallic sine-wave timbre.
  static Uint8List strumPitches(
    List<int> midis, {
    double duration = 1.6,
    double strumGap = 0.022,
  }) {
    if (midis.isEmpty) return silence(duration);
    final sorted = [...midis]..sort();
    final n = (_sampleRate * duration).round();
    final mix = Float64List(n);
    final scale = 0.62 * math.min(1.0, 4.2 / sorted.length);
    for (var i = 0; i < sorted.length; i++) {
      final midi = sorted[i];
      final f0 = 440.0 * math.pow(2, (midi - 69) / 12.0).toDouble();
      final offset = (i * strumGap * _sampleRate).round();
      final rem = n - offset;
      if (rem <= 0) continue;
      // Slightly warmer bass strings, slightly brighter treble strings, unique noise seed per string.
      final brightness = (0.35 + 0.05 * i).clamp(0.30, 0.65);
      final stringAmp = scale * (1.0 - i * 0.05).clamp(0.7, 1.0);
      final plucked = _pluck(
        f0,
        rem,
        amp: stringAmp,
        brightness: brightness,
        seed: 17 + i * 31 + midi,
      );
      for (var k = 0; k < rem; k++) {
        mix[k + offset] += plucked[k];
      }
    }
    // Gentle soft-clipping headroom so dense 6-string strums stay warm and never harsh-clip.
    for (var k = 0; k < n; k++) {
      final x = mix[k];
      mix[k] = x / (1.0 + 0.22 * x.abs());
    }
    return _toWav(mix);
  }

  /// One plucked string at a frequency in hertz.
  ///
  /// Karplus-Strong with Jaffe-Smith 1st-order allpass fractional delay compensating for both the
  /// non-integer period and the 0.5-sample phase delay of the two-point averaging filter, plus
  /// warm low-pass pluck excitation, pick-position comb filtering, acoustic body resonance, and
  /// click-free attack/release envelopes.
  static Float64List _pluck(
    double hz,
    int n, {
    double amp = 0.55,
    double brightness = 0.45,
    int seed = 7,
  }) {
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

    // 1. Warm finger-plucked excitation: 3-pass low-pass-smoothed noise plus pick-position comb
    //    (plucked ~22% from the bridge) and a warm fundamental blend so pitched harmonics lead.
    final raw = Float64List(delayLen);
    final rnd = math.Random(seed);
    for (var i = 0; i < delayLen; i++) {
      raw[i] = rnd.nextDouble() * 2.0 - 1.0;
    }
    final smoothAlpha = (0.22 + 0.25 * brightness).clamp(0.18, 0.55);
    var lpState = 0.0;
    for (var pass = 0; pass < 3; pass++) {
      for (var i = 0; i < delayLen; i++) {
        lpState += smoothAlpha * (raw[i] - lpState);
        raw[i] = lpState;
      }
    }
    final pickDelay = math.max(1, (delayLen * 0.22).round());
    final line = Float64List(delayLen);
    var mean = 0.0;
    for (var i = 0; i < delayLen; i++) {
      final comb = raw[i] - 0.55 * raw[(i + pickDelay) % delayLen];
      // Blend warm fundamental so bass and chords ring with rock-solid pitch identity.
      final phase = 2.0 * math.pi * i / delayLen;
      final v = comb * 0.70 + 0.38 * math.sin(phase);
      line[i] = v;
      mean += v;
    }
    mean /= delayLen;
    var peak = 1e-6;
    for (var i = 0; i < delayLen; i++) {
      line[i] -= mean;
      final a = line[i].abs();
      if (a > peak) peak = a;
    }
    for (var i = 0; i < delayLen; i++) {
      line[i] /= peak;
    }

    // 2. Frequency-compensated string damping: bass strings ring longer (~2.2s), treble decays faster (~1.0s).
    final targetDecaySec = (2.3 - 0.0022 * (hz - 110.0)).clamp(0.85, 2.5);
    final damping = math.pow(0.02, 1.0 / (hz * targetDecaySec)).toDouble().clamp(0.985, 0.9985);

    // 3. Mild acoustic body warmth filter (1-pole low-pass + subtle 190 Hz wood resonance).
    var bodyLp = 0.0;
    const bodyLpAlpha = 0.52;
    var resY1 = 0.0;
    var resY2 = 0.0;
    const resFreq = 190.0;
    const resR = 0.92;
    final resCos = math.cos(2.0 * math.pi * resFreq / _sampleRate);
    final resA1 = -2.0 * resR * resCos;
    const resA2 = resR * resR;
    final resMix = hz > 70.0 ? 0.008 : 0.0;

    var idx = 0;
    var prevRaw = line[delayLen - 1];
    var apPrevIn = 0.0;
    var apPrevOut = 0.0;
    final attackSamples = math.max(1, (_sampleRate * 0.003).round());
    final releaseSamples = math.min(n ~/ 4, (_sampleRate * 0.035).round());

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

      // Apply acoustic body warmth + subtle wood resonance.
      bodyLp += bodyLpAlpha * (cur - bodyLp);
      final resOut = bodyLp - resA1 * resY1 - resA2 * resY2;
      resY2 = resY1;
      resY1 = resOut;
      var sample = bodyLp * 0.92 + resOut * resMix;

      // Click-free 3 ms attack and 35 ms cosine release tail.
      var env = 1.0;
      if (k < attackSamples) {
        env = k / attackSamples;
      } else if (releaseSamples > 0 && k >= n - releaseSamples) {
        final t = (n - 1 - k) / releaseSamples;
        env = 0.5 - 0.5 * math.cos(math.pi * t);
      }
      mix[k] = (sample * amp * env).clamp(-1.0, 1.0);
    }
    if (apPrevOut.isNaN) return Float64List(n);
    return mix;
  }

  static Uint8List tone(double hz, {double duration = 1.2, double amp = 0.65}) {
    final n = (_sampleRate * duration).round();
    return _toWav(_pluck(hz, n, amp: amp));
  }

  /// One steady warm reference tone at a MIDI pitch, for the tuner.
  static Uint8List note(int midi, {double duration = 1.2}) {
    final n = (_sampleRate * duration).round();
    final f0 = 440.0 * math.pow(2, (midi - 69) / 12.0).toDouble();
    final mix = Float64List(n);
    final releaseSamples = math.min(n ~/ 4, (_sampleRate * 0.04).round());
    for (var k = 0; k < n; k++) {
      final t = k / _sampleRate;
      var v = 0.0;
      for (var h = 1; h <= 5; h++) {
        v += math.sin(2 * math.pi * f0 * h * t) / (h * h * 1.15);
      }
      var env = math.exp(-2.2 * t) * math.min(1.0, t / 0.008);
      if (releaseSamples > 0 && k >= n - releaseSamples) {
        final frac = (n - 1 - k) / releaseSamples;
        env *= 0.5 - 0.5 * math.cos(math.pi * frac);
      }
      mix[k] = v * env * 0.55;
    }
    return _toWav(mix);
  }

  static Uint8List silence(double duration) =>
      _toWav(Float64List((_sampleRate * duration).round()));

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
