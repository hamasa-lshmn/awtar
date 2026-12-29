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
      // Subtle ±1.2 cent human string-to-string micro-detune so strummed chords sound organic.
      final microCents = ((i % 3) - 1) * 1.1;
      final f0 = 440.0 * math.pow(2, (midi - 69 + microCents / 100.0) / 12.0).toDouble();
      final offset = (i * strumGap * _sampleRate).round();
      final rem = n - offset;
      if (rem <= 0) continue;
      // Slightly warmer bass strings, brighter treble strings, unique noise seed per string.
      final brightness = (0.36 + 0.06 * i).clamp(0.32, 0.72);
      final stringAmp = scale * (1.0 - i * 0.045).clamp(0.72, 1.0);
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

  /// Renders a melodic sequence of frequencies (e.g. reference + target note, interval, or 8-note
  /// Arabic quarter-tone maqam phrase) into ONE seamless WAV buffer so notes ring naturally into
  /// each other without Android AudioPlayer stop/play stutter.
  static Uint8List noteSequence(
    List<double> freqs, {
    double stepSec = 0.42,
    double noteDur = 0.95,
    double amp = 0.62,
  }) {
    if (freqs.isEmpty) return silence(0.2);
    final totalSec = (freqs.length - 1) * stepSec + noteDur;
    final totalN = (_sampleRate * totalSec).round();
    final mix = Float64List(totalN);
    for (var i = 0; i < freqs.length; i++) {
      final offset = (i * stepSec * _sampleRate).round();
      final len = math.min((_sampleRate * noteDur).round(), totalN - offset);
      if (len <= 0) continue;
      final plucked = _pluck(
        freqs[i],
        len,
        amp: amp,
        brightness: 0.50,
        seed: 41 + i * 29,
      );
      for (var k = 0; k < len; k++) {
        mix[offset + k] += plucked[k];
      }
    }
    for (var k = 0; k < totalN; k++) {
      final x = mix[k];
      mix[k] = x / (1.0 + 0.18 * x.abs());
    }
    return _toWav(mix);
  }

  /// Renders a progression of chords (e.g. tonic context chord I -> target degree chord) into ONE
  /// seamless WAV buffer with sample-accurate spacing.
  static Uint8List chordSequence(
    List<List<int>> chords, {
    double stepSec = 1.05,
    double chordDur = 1.25,
    double strumGap = 0.026,
  }) {
    if (chords.isEmpty) return silence(0.2);
    final totalSec = (chords.length - 1) * stepSec + chordDur;
    final totalN = (_sampleRate * totalSec).round();
    final mix = Float64List(totalN);
    for (var ci = 0; ci < chords.length; ci++) {
      final sorted = [...chords[ci]]..sort();
      if (sorted.isEmpty) continue;
      final chordStart = (ci * stepSec * _sampleRate).round();
      final chordLen = math.min((_sampleRate * chordDur).round(), totalN - chordStart);
      final scale = 0.58 * math.min(1.0, 4.0 / sorted.length);
      for (var i = 0; i < sorted.length; i++) {
        final midi = sorted[i];
        final f0 = 440.0 * math.pow(2, (midi - 69) / 12.0).toDouble();
        final off = chordStart + (i * strumGap * _sampleRate).round();
        final rem = math.min(chordLen - (i * strumGap * _sampleRate).round(), totalN - off);
        if (rem <= 0) continue;
        final plucked = _pluck(
          f0,
          rem,
          amp: scale * (1.0 - i * 0.045).clamp(0.72, 1.0),
          brightness: (0.38 + 0.05 * i).clamp(0.32, 0.70),
          seed: 101 + ci * 73 + i * 31 + midi,
        );
        for (var k = 0; k < rem; k++) {
          mix[off + k] += plucked[k];
        }
      }
    }
    for (var k = 0; k < totalN; k++) {
      final x = mix[k];
      mix[k] = x / (1.0 + 0.22 * x.abs());
    }
    return _toWav(mix);
  }

  /// Crisp wooden metronome click (higher accented downbeat or softer beat tick).
  static Uint8List click({bool accent = false}) {
    const dur = 0.045;
    final n = (_sampleRate * dur).round();
    final mix = Float64List(n);
    final f0 = accent ? 1560.0 : 1040.0;
    final f1 = accent ? 2980.0 : 1980.0;
    final gain = accent ? 0.80 : 0.52;
    for (var k = 0; k < n; k++) {
      final t = k / _sampleRate;
      final env = math.exp(-t * 140.0) * math.min(1.0, t / 0.001);
      final body = 0.72 * math.sin(2.0 * math.pi * f0 * t) +
          0.28 * math.sin(2.0 * math.pi * f1 * t);
      mix[k] = body * env * gain;
    }
    return _toWav(mix);
  }

  /// One plucked string at a frequency in hertz.
  ///
  /// Karplus-Strong with Jaffe-Smith 1st-order allpass fractional delay compensating for both the
  /// non-integer period and the 0.5-sample phase delay of the two-point averaging filter, plus
  /// organic plectrum/finger pluck excitation, pick-position comb filtering, dual-band acoustic
  /// wood body resonance (air ~110 Hz + top plate ~220 Hz), and click-free envelopes.
  static Float64List _pluck(
    double hz,
    int n, {
    double amp = 0.55,
    double brightness = 0.48,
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

    // 1. Acoustic pluck excitation: 2-pass smoothed noise + pick-position comb (~20% from bridge)
    //    so natural woody harmonics lead instead of an artificial sine-wave timbre.
    final raw = Float64List(delayLen);
    final rnd = math.Random(seed);
    for (var i = 0; i < delayLen; i++) {
      raw[i] = rnd.nextDouble() * 2.0 - 1.0;
    }
    final smoothAlpha = (0.28 + 0.30 * brightness).clamp(0.24, 0.65);
    var lpState = 0.0;
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < delayLen; i++) {
        lpState += smoothAlpha * (raw[i] - lpState);
        raw[i] = lpState;
      }
    }
    final pickDelay = math.max(1, (delayLen * 0.20).round());
    final line = Float64List(delayLen);
    // Keep tiny fundamental anchor only on sub-bass (< 95 Hz) so E1/C2 stay rock-solid in pitch.
    final bassFund = hz < 95.0 ? 0.24 : 0.06;
    var mean = 0.0;
    for (var i = 0; i < delayLen; i++) {
      final comb = raw[i] - 0.58 * raw[(i + pickDelay) % delayLen];
      final phase = 2.0 * math.pi * i / delayLen;
      final v = comb * (1.0 - bassFund) + bassFund * math.sin(phase);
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

    // 2. Frequency-compensated string damping: bass strings ring longer (~2.4s), treble decays faster (~1.1s).
    final targetDecaySec = (2.4 - 0.0021 * (hz - 110.0)).clamp(0.90, 2.6);
    final damping = math.pow(0.02, 1.0 / (hz * targetDecaySec)).toDouble().clamp(0.986, 0.9988);

    // 3. Acoustic body shaping: gentle 1-pole warmth + parallel Helmholtz (112 Hz) & top-plate (215 Hz) resonances.
    var bodyLp = 0.0;
    final bodyLpAlpha = (0.52 + 0.16 * brightness).clamp(0.45, 0.72);
    var airY1 = 0.0, airY2 = 0.0;
    const airR = 0.93;
    final airA1 = -2.0 * airR * math.cos(2.0 * math.pi * 112.0 / _sampleRate);
    const airA2 = airR * airR;

    var topY1 = 0.0, topY2 = 0.0;
    const topR = 0.91;
    final topA1 = -2.0 * topR * math.cos(2.0 * math.pi * 215.0 / _sampleRate);
    const topA2 = topR * topR;

    // Gate body resonances above 75 Hz so sub-bass notes keep pure fundamental energy.
    final airMix = hz > 75.0 ? 0.006 : 0.0;
    final topMix = hz > 75.0 ? 0.009 : 0.0;

    var idx = 0;
    var prevRaw = line[delayLen - 1];
    var apPrevIn = 0.0;
    var apPrevOut = 0.0;
    final attackSamples = math.max(1, (_sampleRate * 0.0022).round());
    final pickClickSamples = math.max(1, (_sampleRate * 0.0045).round());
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

      bodyLp += bodyLpAlpha * (cur - bodyLp);
      final airOut = bodyLp - airA1 * airY1 - airA2 * airY2;
      airY2 = airY1;
      airY1 = airOut;
      final topOut = bodyLp - topA1 * topY1 - topA2 * topY2;
      topY2 = topY1;
      topY1 = topOut;

      var sample = bodyLp * 0.90 + airOut * airMix + topOut * topMix;

      // Subtle 4.5 ms acoustic plectrum transient on attack (skipped on very low bass).
      if (k < pickClickSamples && hz > 75.0) {
        final clickEnv = (1.0 - k / pickClickSamples);
        sample += (cur - prevRaw) * 0.14 * clickEnv;
      }

      // Click-free 2.2 ms attack and 35 ms cosine release tail.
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

  /// Warm acoustic reference tone at a MIDI pitch, for the tuner: blends a gentle plucked attack
  /// with a steady warm fundamental so tuning by ear feels organic and pitch-locked.
  static Uint8List note(int midi, {double duration = 1.3}) {
    final n = (_sampleRate * duration).round();
    final f0 = 440.0 * math.pow(2, (midi - 69) / 12.0).toDouble();
    final plucked = _pluck(f0, n, amp: 0.42, brightness: 0.34, seed: 13 + midi);
    final mix = Float64List(n);
    final releaseSamples = math.min(n ~/ 4, (_sampleRate * 0.045).round());
    for (var k = 0; k < n; k++) {
      final t = k / _sampleRate;
      final warm = math.sin(2.0 * math.pi * f0 * t) +
          0.22 * math.sin(4.0 * math.pi * f0 * t) +
          0.06 * math.sin(6.0 * math.pi * f0 * t);
      var env = math.exp(-1.6 * t) * math.min(1.0, t / 0.008);
      if (releaseSamples > 0 && k >= n - releaseSamples) {
        final frac = (n - 1 - k) / releaseSamples;
        env *= 0.5 - 0.5 * math.cos(math.pi * frac);
      }
      mix[k] = (plucked[k] * 0.55 + warm * env * 0.36).clamp(-1.0, 1.0);
    }
    return _toWav(mix);
  }

  /// Generates raw mono acoustic plucked string PCM samples at 22050 Hz.
  static Float64List pluckSamples(
    double hz,
    int sampleCount, {
    double amp = 0.55,
    double brightness = 0.48,
    int seed = 7,
  }) =>
      _pluck(hz, sampleCount, amp: amp, brightness: brightness, seed: seed);

  /// Encodes mono floating-point PCM in `[-1, 1]` at 22050 Hz as a 16-bit WAV buffer.
  static Uint8List encodeWav(Float64List samples) => _toWav(samples);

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
