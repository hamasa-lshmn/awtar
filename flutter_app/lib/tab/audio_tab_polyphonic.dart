/// Pure-Dart polyphonic guitar/oud pitch extractor via iterative harmonic salience
/// and spectral comb subtraction across onset-segmented slices.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../analysis/stages/fft.dart';
import 'tab.dart' show Tuning;

/// Internal pitch event emitted by either the YIN monophonic or polyphonic stage
/// before Viterbi fretboard fingering optimization.
class RawTranscribedNote {
  const RawTranscribedNote({
    required this.start,
    required this.dur,
    required this.midi,
    required this.confidence,
    required this.onsetCertain,
  });

  final double start;
  final double dur;
  final int midi;
  final double confidence;
  final bool onsetCertain;
}

/// Extracts up to 4 simultaneous playable pitches per onset slice using weighted
/// harmonic salience with spectral comb subtraction so overtones do not spawn ghost notes.
List<RawTranscribedNote> transcribePolyphonicNotes(
  Float64List pcm, {
  required int sampleRate,
  required List<double> onsets,
  required Tuning tuning,
  required double sensitivity,
}) {
  const win = 4096;
  const hop = 1024;
  if (pcm.length < win) return const [];

  final fft = RealFft(win);
  final hann = Float64List(win);
  for (var i = 0; i < win; i++) {
    hann[i] = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / (win - 1)));
  }

  final lowMidi = tuning.strings.reduce(math.min);
  final highMidi = tuning.strings.reduce(math.max) + tuning.maxFret;
  final binHz = sampleRate / win;
  final durTotal = pcm.length / sampleRate;

  final starts = onsets.isNotEmpty
      ? onsets
      : [for (var t = 0.0; t + 0.15 < durTotal; t += 0.25) t];

  final re = Float64List(win);
  final im = Float64List(win);
  final avgMag = Float64List(win ~/ 2);
  final out = <RawTranscribedNote>[];
  final rmsFloor = 0.025 - sensitivity.clamp(0.0, 1.0) * 0.015;
  final secondaryRatio = 0.44 - sensitivity.clamp(0.0, 1.0) * 0.12;
  const hWeights = [1.0, 0.72, 0.50, 0.34, 0.22];

  for (var si = 0; si < starts.length; si++) {
    final t0 = starts[si];
    final t1 = si + 1 < starts.length ? starts[si + 1] : durTotal;
    final sliceDur = (t1 - t0).clamp(0.08, 1.6);
    final bodyStart = ((t0 + 0.018) * sampleRate).round();
    final bodyEnd = math.min(
      pcm.length,
      ((t0 + math.min(sliceDur, 0.22)) * sampleRate).round(),
    );
    if (bodyStart + win > pcm.length) continue;

    avgMag.fillRange(0, avgMag.length, 0.0);
    var frames = 0;
    var energySum = 0.0;
    for (var pos = bodyStart;
        pos + win <= math.max(bodyStart + win, bodyEnd) && frames < 3;
        pos += hop) {
      if (pos + win > pcm.length) break;
      for (var i = 0; i < win; i++) {
        final s = pcm[pos + i];
        energySum += s * s;
        re[i] = s * hann[i];
        im[i] = 0.0;
      }
      fft.transform(re, im);
      for (var k = 1; k < avgMag.length; k++) {
        avgMag[k] += math.sqrt(re[k] * re[k] + im[k] * im[k]);
      }
      frames++;
    }
    if (frames == 0) continue;
    final rms = math.sqrt(energySum / (frames * win));
    if (rms < rmsFloor) continue;
    for (var k = 1; k < avgMag.length; k++) {
      avgMag[k] /= frames;
    }

    final residual = Float64List.fromList(avgMag);
    final picked = <({int midi, double score})>[];
    var topScore = 0.0;

    for (var voice = 0; voice < 4; voice++) {
      var bestMidi = -1;
      var bestScore = 0.0;

      for (var m = lowMidi; m <= highMidi; m++) {
        if (picked.any((p) => p.midi == m)) continue;
        final f0 = 440.0 * math.pow(2, (m - 69) / 12.0).toDouble();
        var sal = 0.0;
        var fundEnergy = 0.0;
        for (var h = 0; h < hWeights.length; h++) {
          final b = ((f0 * (h + 1)) / binHz).round();
          if (b < 2 || b >= residual.length - 1) break;
          final localPeak = math.max(
            residual[b],
            math.max(residual[b - 1], residual[b + 1]),
          );
          if (h == 0) fundEnergy = localPeak;
          sal += hWeights[h] * localPeak;
        }
        if (fundEnergy < 0.04 * sal) continue;
        if (picked.any((p) => p.midi == m - 12)) sal *= 0.58;
        if (sal > bestScore) {
          bestScore = sal;
          bestMidi = m;
        }
      }

      if (bestMidi < 0 || bestScore <= 0.12) break;
      if (voice == 0) {
        topScore = bestScore;
      } else if (bestScore < topScore * secondaryRatio) {
        break;
      }
      picked.add((midi: bestMidi, score: bestScore));

      final f0 = 440.0 * math.pow(2, (bestMidi - 69) / 12.0).toDouble();
      for (var h = 1; h <= 6; h++) {
        final b = ((f0 * h) / binHz).round();
        for (var d = -1; d <= 1; d++) {
          final idx = b + d;
          if (idx > 0 && idx < residual.length) {
            residual[idx] *= d == 0 ? 0.10 : 0.35;
          }
        }
      }
    }

    for (final p in picked) {
      out.add(RawTranscribedNote(
        start: t0,
        dur: sliceDur,
        midi: p.midi,
        confidence: (p.score / math.max(1e-6, topScore)).clamp(0.3, 1.0),
        onsetCertain: onsets.isNotEmpty,
      ));
    }
  }
  return out;
}
