import 'dart:math' as math;
import 'dart:typed_data';

/// Synthesised chord audio.
///
/// A chord is a strummed voicing of its own notes, built from the same plucked-string model as the
/// launch plucks: each string is a decaying harmonic series at its real pitch, the strings start a
/// few milliseconds apart like a hand crossing them, and the low strings ring longer. Nothing is
/// sampled, so C, G, Am and F are genuinely different sounds because they are different pitches.
class ChordSynth {
  static const int _sampleRate = 22050;

  /// MIDI pitches for a chord name, low to high. Falls back to a close triad when the chord has no
  /// open guitar shape.
  static List<int> pitchesFor(String chord, {List<int> openMidi = const [64, 59, 55, 50, 45, 40]}) {
    const shapes = <String, List<int?>>{
      'C': [0, 1, 0, 2, 3, null],
      'C#': [null, 2, 1, 3, 4, null],
      'D': [2, 3, 2, 0, null, null],
      'D#': [null, 4, 3, 1, null, null],
      'E': [0, 0, 1, 2, 2, 0],
      'F': [1, 1, 2, 3, 3, 1],
      'F#': [2, 2, 3, 4, 4, 2],
      'G': [3, 0, 0, 0, 2, 3],
      'G#': [4, 1, 1, 1, 3, 4],
      'A': [0, 2, 2, 2, 0, null],
      'A#': [null, 3, 3, 3, 1, null],
      'B': [null, 4, 4, 4, 2, null],
    };
    final m = RegExp(r'^([A-G][#b]?)').firstMatch(chord);
    var root = m?.group(1) ?? 'C';
    if (root.endsWith('b')) {
      const flats = {'Db': 'C#', 'Eb': 'D#', 'Gb': 'F#', 'Ab': 'G#', 'Bb': 'A#'};
      root = flats[root] ?? root;
    }
    final quality = chord.substring(m?.group(1)?.length ?? 0);
    final shape = shapes[root];
    if (shape == null) return const [];
    final frets = <int?>[...shape];
    // minor and seventh chords: raise the third by one fret on the shape's third string
    if (quality.startsWith('m') && !quality.startsWith('maj')) {
      if (frets[1] != null && frets[1]! > 0) frets[1] = frets[1]! - 1;
    }
    final out = <int>[];
    for (var s = 0; s < 6; s++) {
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
    final n = (_sampleRate * duration).round();
    final mix = Float64List(n);
    final strumGap = 0.018;
    for (var i = 0; i < pitches.length; i++) {
      final midi = pitches[i];
      final f0 = 440.0 * math.pow(2, (midi - 69) / 12);
      final offset = (i * strumGap * _sampleRate).round();
      // low strings ring longer than high ones
      final decay = 2.4 + (pitches.length - i) * 0.35;
      for (var k = 0; k + offset < n; k++) {
        final t = k / _sampleRate;
        var v = 0.0;
        for (var h = 1; h <= 6; h++) {
          v += math.sin(2 * math.pi * f0 * h * t + h * 0.7) / (h * h * 1.6);
        }
        final attack = math.min(1.0, t / 0.004);
        mix[k + offset] += v * math.exp(-decay * t) * attack * 0.22;
      }
    }
    return _toWav(mix);
  }

  /// One plucked string at a frequency in hertz. Maqam degrees are not all on the equal-tempered
  /// grid — a half-flat is roughly 50 cents off a semitone — so the synth takes a frequency, and
  /// [note] is the equal-tempered convenience wrapper.
  /// A plucked string, by Karplus-Strong: a short burst of noise circulating in a delay line one
  /// period long, averaged with its own last sample every round. The average is a low-pass, so the
  /// top of the sound dies first and what is left is the string's own decaying series of partials.
  /// That is what a plucked string does; a sum of sines at fixed amplitudes is a reed organ, which
  /// is what the ear training was playing before.
  static Float64List _pluck(double hz, int n, {double amp = 0.5, double brightness = 0.5}) {
    final mix = Float64List(n);
    if (hz <= 0 || n <= 0) return mix;
    final period = (_sampleRate / hz).round();
    if (period < 3) return mix;
    final line = Float64List(period);
    final rnd = math.Random(7);
    // the pluck's own noise: the pick's position and hardness decide how bright it starts
    for (var i = 0; i < period; i++) {
      line[i] = (rnd.nextDouble() * 2 - 1) * (1 - brightness * i / period);
    }
    var idx = 0;
    var last = 0.0;
    // a little damping per period, so the string fades like a string and not like a loop
    const damping = 0.996;
    for (var k = 0; k < n; k++) {
      final v = line[idx];
      final next = line[(idx + 1) % period];
      final filtered = 0.5 * (v + next) * damping;
      line[idx] = filtered;
      idx = (idx + 1) % period;
      last = filtered;
      mix[k] = v * amp;
    }
    if (last.isNaN) return Float64List(n);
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
    final f0 = 440.0 * math.pow(2, (midi - 69) / 12);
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
    final data = Int16List(n);
    for (var i = 0; i < n; i++) {
      data[i] = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    }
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
    u32(_sampleRate);
    u32(_sampleRate * 2);
    u16(2);
    u16(16);
    str('data');
    u32(n * 2);
    for (final s in data) {
      u16(s & 0xFFFF);
    }
    return bytes.toBytes();
  }
}
