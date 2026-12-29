import 'dart:math' as math;
import 'dart:typed_data';

import '../tab/audio_tab_models.dart';
import 'chord_synth.dart';

/// Synthesizes full polyphonic acoustic guitar/oud WAV playback for any [AudioTabResult]
/// (at 0.5x, 0.75x, or 1.0x tempo without changing pitch), single-note/slice auditioning,
/// and built-in realistic acoustic guitar demo riffs for instant 1-tap Audio-to-Tab trials.
class TabSynth {
  static const int sampleRate = 22050;

  /// Renders the entire [tab] into ONE seamless WAV buffer at [speed] (`0.5..1.5`),
  /// keeping original pitch while stretching note start times and ringing tails naturally.
  static Uint8List renderTabWav(
    AudioTabResult tab, {
    double speed = 1.0,
    double maxDurationSeconds = 90.0,
  }) {
    if (tab.notes.isEmpty) return ChordSynth.silence(0.25);
    final safeSpeed = speed.clamp(0.4, 2.0);
    final totalSec = math.min(
      maxDurationSeconds,
      (tab.duration / safeSpeed) + 0.85,
    );
    final totalSamples = math.max(1024, (totalSec * sampleRate).round());
    final mix = Float64List(totalSamples);
    final isOud = tab.tuningId == 'oud';
    final isBass = tab.tuningId == 'bass';

    for (var i = 0; i < tab.notes.length; i++) {
      final n = tab.notes[i];
      final startSec = n.start / safeSpeed;
      if (startSec >= totalSec - 0.05) continue;
      final offset = (startSec * sampleRate).round().clamp(0, totalSamples - 1);
      final ringSec = ((n.dur / safeSpeed) + 0.55).clamp(0.32, 2.2);
      final len = math.min((ringSec * sampleRate).round(), totalSamples - offset);
      if (len < 64) continue;

      final hz = 440.0 * math.pow(2, (n.midi - 69) / 12.0).toDouble();
      final brightness = isBass
          ? 0.28
          : isOud
              ? 0.62
              : (0.42 + (5 - n.stringIndex.clamp(0, 5)) * 0.045).clamp(0.35, 0.68);
      final amp = n.technique == TabTechnique.none ? 0.54 : 0.44;
      final plucked = ChordSynth.pluckSamples(
        hz,
        len,
        amp: amp,
        brightness: brightness,
        seed: 53 + i * 19 + n.midi,
      );
      for (var k = 0; k < len; k++) {
        mix[offset + k] += plucked[k];
      }
    }

    // Smooth headroom limiter so dense chords stay warm and never clip.
    for (var k = 0; k < totalSamples; k++) {
      final x = mix[k];
      mix[k] = x / (1.0 + 0.25 * x.abs());
    }
    return ChordSynth.encodeWav(mix);
  }

  /// Renders a single tapped note (or simultaneous chord slice) for instant fretboard auditioning.
  static Uint8List auditionSliceWav(List<AudioTabNote> slice) {
    if (slice.isEmpty) return ChordSynth.silence(0.15);
    return ChordSynth.strumPitches(
      [for (final n in slice) n.midi],
      duration: 1.15,
      strumGap: slice.length > 1 ? 0.018 : 0.0,
    );
  }

  /// Synthesizes a clean, musical acoustic guitar Nahawand/Am riff directly as mono PCM at 22050 Hz
  /// so users can test Audio-to-Tab immediately in 1 tap (both Solo Melody and Polyphonic Arpeggio).
  static Float64List demoRiffPcm({bool polyphonic = false}) {
    const step = 0.34;
    final events = <({double t, List<int> midis, double dur})>[
      if (!polyphonic) ...const [
        // Classic Am / Arabic Nahawand melodic riff (A2..A4) with repeated bass notes & turnaround
        (t: 0.05, midis: [45], dur: 0.32), // A2 (open A)
        (t: 0.05 + step * 1, midis: [45], dur: 0.32), // repeated A2
        (t: 0.05 + step * 2, midis: [52], dur: 0.32), // E3
        (t: 0.05 + step * 3, midis: [57], dur: 0.32), // A3
        (t: 0.05 + step * 4, midis: [60], dur: 0.48), // C4
        (t: 0.05 + step * 5.5, midis: [59], dur: 0.32), // B3
        (t: 0.05 + step * 6.5, midis: [57], dur: 0.48), // A3
        (t: 0.05 + step * 8, midis: [55], dur: 0.32), // G3
        (t: 0.05 + step * 9, midis: [57], dur: 0.32), // A3
        (t: 0.05 + step * 10, midis: [60], dur: 0.32), // C4
        (t: 0.05 + step * 11, midis: [64], dur: 0.48), // E4
        (t: 0.05 + step * 12.5, midis: [62], dur: 0.32), // D4
        (t: 0.05 + step * 13.5, midis: [60], dur: 0.32), // C4
        (t: 0.05 + step * 14.5, midis: [59], dur: 0.32), // B3
        (t: 0.05 + step * 15.5, midis: [57], dur: 0.80), // A3
      ] else ...const [
        // Polyphonic acoustic fingerstyle arpeggio + double stops (Am -> F -> C -> E)
        (t: 0.05, midis: [45, 57, 60], dur: 0.65), // Am triad
        (t: 0.05 + step * 2, midis: [52, 64], dur: 0.55), // E3 + E4
        (t: 0.05 + step * 4, midis: [41, 53, 57], dur: 0.65), // F triad
        (t: 0.05 + step * 6, midis: [48, 60], dur: 0.55), // C3 + C4
        (t: 0.05 + step * 8, midis: [48, 55, 60], dur: 0.65), // C triad
        (t: 0.05 + step * 10, midis: [52, 64], dur: 0.55), // E3 + E4
        (t: 0.05 + step * 12, midis: [40, 52, 56], dur: 0.65), // E major triad
        (t: 0.05 + step * 14, midis: [45, 52, 57], dur: 0.90), // Am resolve
      ],
    ];

    final totalSec = events.last.t + events.last.dur + 0.35;
    final totalN = (totalSec * sampleRate).round();
    final mix = Float64List(totalN);

    for (var ei = 0; ei < events.length; ei++) {
      final ev = events[ei];
      final baseOff = (ev.t * sampleRate).round();
      for (var vi = 0; vi < ev.midis.length; vi++) {
        final midi = ev.midis[vi];
        final off = baseOff + (vi * 0.010 * sampleRate).round();
        final len = math.min(((ev.dur + 0.25) * sampleRate).round(), totalN - off);
        if (len < 64) continue;
        final hz = 440.0 * math.pow(2, (midi - 69) / 12.0).toDouble();
        final p = ChordSynth.pluckSamples(
          hz,
          len,
          amp: 0.55 / math.sqrt(ev.midis.length),
          brightness: 0.50,
          seed: 91 + ei * 37 + vi * 17,
        );
        for (var k = 0; k < len; k++) {
          mix[off + k] += p[k];
        }
      }
    }
    for (var k = 0; k < totalN; k++) {
      final x = mix[k];
      mix[k] = x / (1.0 + 0.22 * x.abs());
    }
    return mix;
  }
}
