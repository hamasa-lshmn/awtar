import 'dart:math' as math;
import 'dart:typed_data';

import '../analysis/pipeline.dart';
import '../tab/tab.dart' show Note;

/// One sung or played line, transcribed from audio.
///
/// This is a monophonic transcriber and says so: it finds the strongest pitch in each frame and
/// follows it. On a single line — a sung melody, a lead guitar, a whistle — that is the right tool.
/// On a full band it will follow whatever is loudest, which is why the screen labels its output as a
/// reading of the top line rather than the song's harmony.
class TranscribedNote {
  const TranscribedNote({
    required this.start,
    required this.dur,
    required this.midi,
    required this.cents,
  });

  final double start;
  final double dur;

  /// The nearest equal-tempered note.
  final int midi;

  /// How far the sounding pitch sits from that note, in cents. A sung note is rarely at 0.
  final double cents;

  Note toNote() => Note(start: start, dur: dur, midi: midi);
}

/// Harmonic product spectrum: the fundamental is the pitch whose own harmonics all line up.
double _pitchOf(Float64List mag, double binHz, double minHz, double maxHz) {
  var best = 0.0;
  var bestScore = 0.0;
  final lo = math.max(2, (minHz / binHz).floor());
  final hi = math.min(mag.length ~/ 4, (maxHz / binHz).ceil());
  for (var k = lo; k <= hi; k++) {
    var score = 1.0;
    for (var h = 1; h <= 4; h++) {
      final idx = k * h;
      if (idx >= mag.length) break;
      score *= math.pow(mag[idx], 1 / h).toDouble();
    }
    if (score > bestScore) {
      bestScore = score;
      best = k.toDouble();
    }
  }
  if (best == 0) return 0;
  // refine with a parabola through the neighbours, which is what makes the cents reading useful
  final k = best.toInt();
  if (k > 0 && k + 1 < mag.length) {
    final a = mag[k - 1], b = mag[k], c = mag[k + 1];
    final denom = a - 2 * b + c;
    if (denom.abs() > 1e-12) {
      final delta = 0.5 * (a - c) / denom;
      if (delta.abs() < 1) return (k + delta) * binHz;
    }
  }
  return best * binHz;
}

/// Transcribe the top line of [pcm] into notes.
///
/// [minNoteSeconds] drops blips; [gapSeconds] joins a note that is re-attacked within a gap.
List<TranscribedNote> transcribeMelody(
  Float64List pcm, {
  int sampleRate = 22050,
  int win = 2048,
  int hop = 256,
  double minHz = 70,
  double maxHz = 1200,
  double minNoteSeconds = 0.09,
  double gapSeconds = 0.05,
  double silenceFloor = 0.004,
}) {
  final spectra = Analyzer(win: win, hop: hop, sampleRate: sampleRate).spectra(pcm);
  final binHz = sampleRate / win;
  final frameSeconds = hop / sampleRate;

  final frames = <({int midi, double cents, double rms})>[];
  for (var i = 0; i < spectra.length; i++) {
    final mag = spectra[i];
    var energy = 0.0;
    for (var k = 1; k < mag.length; k++) {
      energy += mag[k] * mag[k];
    }
    final rms = math.sqrt(energy / mag.length);
    if (rms < silenceFloor) {
      frames.add((midi: -1, cents: 0, rms: rms));
      continue;
    }
    final hz = _pitchOf(mag, binHz, minHz, maxHz);
    if (hz <= 0) {
      frames.add((midi: -1, cents: 0, rms: rms));
      continue;
    }
    final exact = 69 + 12 * (math.log(hz / 440.0) / math.ln2);
    final midi = exact.round();
    frames.add((midi: midi, cents: (exact - midi) * 100, rms: rms));
  }

  // group equal consecutive notes into runs
  final runs = <({int midi, double start, double end, double cents})>[];
  for (var i = 0; i < frames.length; i++) {
    final f = frames[i];
    final t = i * frameSeconds;
    if (f.midi < 0) continue;
    if (runs.isNotEmpty && runs.last.midi == f.midi && t - runs.last.end < gapSeconds) {
      final last = runs.removeLast();
      runs.add((midi: f.midi, start: last.start, end: t + frameSeconds,
                cents: (last.cents * 0.7 + f.cents * 0.3)));
    } else {
      runs.add((midi: f.midi, start: t, end: t + frameSeconds, cents: f.cents));
    }
  }

  final out = <TranscribedNote>[];
  for (final r in runs) {
    final dur = r.end - r.start;
    if (dur < minNoteSeconds) continue;
    out.add(TranscribedNote(start: r.start, dur: dur, midi: r.midi, cents: r.cents));
  }
  return out;
}
