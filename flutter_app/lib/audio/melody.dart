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
    this.onsetCertain = true,
  });

  final double start;
  final double dur;

  /// The nearest equal-tempered note.
  final int midi;

  /// How far the sounding pitch sits from that note, in cents. A sung note is rarely at 0.
  final double cents;

  /// False when no attack was heard near this note's start: the pitch tracker found the note, but
  /// nothing in the recording says exactly when it began, so the start is where the pitch settled
  /// and not where a player would put the beat. Anything that draws rhythm should say so rather
  /// than print a start it does not have.
  final bool onsetCertain;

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

/// Fold a note that lands an octave away from its neighbours back to the octave nearest the running
/// median of the notes before it.
///
/// A pitch tracker that doubles or halves the period for one frame reports the same note an octave
/// out. Left alone it turns a smooth line into a staircase, and transposing the whole line into an
/// instrument's range does not fix that, it only moves the staircase. This is a correction to the
/// transcription, so it runs before anything is transposed.
List<TranscribedNote> foldOctaves(List<TranscribedNote> notes) {
  if (notes.length < 5) return notes;

  // One pass over the line: every note goes in whichever octave sits closest to the notes just
  // before it. The window is six notes because four is short enough for one bad reading to drag the
  // median with it, and the candidates go two octaves either way because a tracker can be two off.
  List<TranscribedNote> pass(List<TranscribedNote> input) {
    final out = <TranscribedNote>[];
    for (var i = 0; i < input.length; i++) {
      final n = input[i];
      if (i < 3) {
        out.add(n);
        continue;
      }
      final window = out.sublist(out.length >= 6 ? out.length - 6 : 0).map((e) => e.midi).toList()
        ..sort();
      final median = window[window.length ~/ 2].toDouble();
      var best = n.midi;
      var bestDistance = (n.midi - median).abs();
      for (final octave in const [-2, -1, 1, 2]) {
        final candidate = n.midi + octave * 12;
        final distance = (candidate - median).abs();
        if (distance + 0.5 < bestDistance) {
          best = candidate;
          bestDistance = distance;
        }
      }
      out.add(TranscribedNote(
        start: n.start,
        dur: n.dur,
        midi: best,
        cents: n.cents,
        onsetCertain: n.onsetCertain,
      ));
    }
    return out;
  }

  // A note whose neighbours agree with each other and not with it is the tracker, not the tune.
  // This catches the ones that survive the forward pass because they dragged the median first.
  List<TranscribedNote> settle(List<TranscribedNote> input) {
    final out = List<TranscribedNote>.from(input);
    for (var i = 1; i < out.length - 1; i++) {
      final before = out[i - 1].midi;
      final after = out[i + 1].midi;
      if ((before - after).abs() > 6) continue;
      final anchor = (before + after) / 2;
      final n = out[i];
      if ((n.midi - anchor).abs() <= 6) continue;
      var best = n.midi;
      var bestDistance = (n.midi - anchor).abs();
      for (final octave in const [-2, -1, 1, 2]) {
        final candidate = n.midi + octave * 12;
        final distance = (candidate - anchor).abs();
        if (distance + 0.5 < bestDistance) {
          best = candidate;
          bestDistance = distance;
        }
      }
      out[i] = TranscribedNote(
        start: n.start,
        dur: n.dur,
        midi: best,
        cents: n.cents,
        onsetCertain: n.onsetCertain,
      );
    }
    return out;
  }

  // Forward and backward passes can disagree near transitions. Where they agree, keep the consensus;
  // where they disagree, pick whichever sits closer to the surrounding agreed context (or median).
  final forward = settle(pass(notes));
  final backward = settle(pass(notes.reversed.toList()).reversed.toList());
  final agreedMidis = [
    for (var i = 0; i < notes.length; i++)
      if (forward[i].midi == backward[i].midi) forward[i].midi,
  ]..sort();
  final fallbackMedian = agreedMidis.isNotEmpty
      ? agreedMidis[agreedMidis.length ~/ 2].toDouble()
      : ([for (final n in notes) n.midi]..sort())[notes.length ~/ 2].toDouble();

  final merged = <TranscribedNote>[];
  for (var i = 0; i < notes.length; i++) {
    if (forward[i].midi == backward[i].midi) {
      merged.add(forward[i]);
      continue;
    }
    var refSum = 0.0;
    var refCount = 0;
    for (var d = -2; d <= 2; d++) {
      final j = i + d;
      if (d == 0 || j < 0 || j >= notes.length) continue;
      if (forward[j].midi == backward[j].midi) {
        refSum += forward[j].midi;
        refCount++;
      }
    }
    final ref = refCount > 0 ? refSum / refCount : fallbackMedian;
    final distF = (forward[i].midi - ref).abs();
    final distB = (backward[i].midi - ref).abs();
    merged.add(distF <= distB ? forward[i] : backward[i]);
  }
  return settle(merged);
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
  final binHz = sampleRate / win;
  final frameSeconds = hop / sampleRate;
  // Compensate Parseval scaling (1/win) and Hann window power gain (3/8) so RMS matches time-domain.
  final rmsScale = math.sqrt(2.0 * (8.0 / 3.0)) / win;

  final frames = <({int midi, double cents, double rms})>[];
  Analyzer(win: win, hop: hop, sampleRate: sampleRate).forEachSpectrum(pcm, (_, mag) {
    var energy = 0.0;
    for (var k = 1; k < mag.length; k++) {
      energy += mag[k] * mag[k];
    }
    final rms = math.sqrt(energy) * rmsScale;
    if (rms < silenceFloor) {
      frames.add((midi: -1, cents: 0, rms: rms));
      return;
    }
    final hz = _pitchOf(mag, binHz, minHz, maxHz);
    if (hz <= 0) {
      frames.add((midi: -1, cents: 0, rms: rms));
      return;
    }
    final exact = 69 + 12 * (math.log(hz / 440.0) / math.ln2);
    final midi = exact.round();
    frames.add((midi: midi, cents: (exact - midi) * 100, rms: rms));
  });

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

  // Onsets need their own short window: the pitch window is 93 ms at 22050 Hz, which smears a
  // plucked attack across eight frames. 512 samples with a 128-sample hop is 5.8 ms per frame.
  final onsetTimes = _onsets(pcm, sampleRate);

  // Every attack is given to one note, and every note takes its start from an attack when there is
  // one near it. The pitch window is 93 ms wide, so where a note starts in the pitch frames is a
  // late guess; the attack is the only thing in the signal that knows. One-to-one, because two
  // notes must not both claim the same attack, and the nearest pair wins.
  final pairs = <({int run, int onset, double distance})>[];
  for (var i = 0; i < runs.length; i++) {
    for (var j = 0; j < onsetTimes.length; j++) {
      final d = (onsetTimes[j] - runs[i].start).abs();
      if (d <= 0.12) pairs.add((run: i, onset: j, distance: d));
    }
  }
  pairs.sort((a, b) => a.distance.compareTo(b.distance));
  final startOf = <int, double>{};
  final usedOnset = <int>{};
  for (final pair in pairs) {
    if (startOf.containsKey(pair.run) || usedOnset.contains(pair.onset)) continue;
    startOf[pair.run] = onsetTimes[pair.onset];
    usedOnset.add(pair.onset);
  }

  final snapped = <({int midi, double start, double end, double cents, bool certain})>[];
  for (var i = 0; i < runs.length; i++) {
    final r = runs[i];
    final onset = startOf[i];
    snapped.add((
      midi: r.midi,
      start: onset ?? r.start,
      end: r.end,
      cents: r.cents,
      certain: onset != null,
    ));
  }

  final out = <TranscribedNote>[];
  for (final r in snapped) {
    final dur = r.end - r.start;
    if (dur < minNoteSeconds) continue;
    out.add(TranscribedNote(
      start: r.start,
      dur: dur,
      midi: r.midi,
      cents: r.cents,
      onsetCertain: r.certain,
    ));
  }
  return out;
}

/// Attack times from a short-window spectral flux: 512-sample frames, 128-sample hop, Hann window,
/// half-wave-rectified difference against the previous frame, three-frame median filter, adaptive
/// threshold over 150 ms, and at least 40 ms between two attacks. Streamed frame-by-frame so long
/// recordings never allocate hundreds of megabytes of spectra.
List<double> _onsets(Float64List pcm, int sampleRate) {
  const win = 512;
  const hop = 128;
  if (pcm.length < win * 4) return const [];
  final hopSeconds = hop / sampleRate;
  final prev = Float64List(win ~/ 2);
  final fluxList = <double>[];
  Analyzer(win: win, hop: hop, sampleRate: sampleRate).forEachSpectrum(pcm, (frameIdx, mag) {
    if (frameIdx > 0) {
      var sum = 0.0;
      for (var k = 1; k < mag.length; k++) {
        final d = mag[k] - prev[k];
        if (d > 0) sum += d;
      }
      fluxList.add(sum);
    }
    prev.setAll(0, mag);
  });
  if (fluxList.length < 3) return const [];
  final flux = Float64List.fromList(fluxList);
  final smooth = Float64List(flux.length);
  for (var i = 0; i < flux.length; i++) {
    final a = flux[math.max(0, i - 1)];
    final b = flux[i];
    final c = flux[math.min(flux.length - 1, i + 1)];
    smooth[i] = (a + b + c) / 3;
  }
  final window = math.max(3, (0.15 / hopSeconds).round());
  final minGap = math.max(1, (0.04 / hopSeconds).round());
  final peaks = <int>[];
  for (var i = 1; i < smooth.length - 1; i++) {
    if (smooth[i] < smooth[i - 1] || smooth[i] < smooth[i + 1]) continue;
    var sum = 0.0;
    var n = 0;
    for (var k = math.max(0, i - window); k <= math.min(smooth.length - 1, i + window); k++) {
      sum += smooth[k];
      n++;
    }
    if (smooth[i] < (sum / n) * 1.5 || smooth[i] <= 0) continue;
    if (peaks.isNotEmpty && i - peaks.last < minGap) {
      if (smooth[i] > smooth[peaks.last]) peaks[peaks.length - 1] = i;
      continue;
    }
    peaks.add(i);
  }
  return [for (final p in peaks) p * hopSeconds];
}
