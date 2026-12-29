/// Pure-Dart Audio-to-Tab DSP engine:
///  * Spectral-flux onset detector with log-magnitude compression
///  * YIN (CMNDF) monophonic pitch tracker with onset-driven repeated-note splitting
///  * Delegates polyphonic extraction to `audio_tab_polyphonic.dart`
///  * Delegates Viterbi DP fingering + technique detection to `audio_tab_fingering.dart`
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../analysis/stages/fft.dart';
import 'audio_tab_fingering.dart';
import 'audio_tab_models.dart';
import 'audio_tab_polyphonic.dart';
import 'tab.dart' show Tuning, tunings;

export 'audio_tab_models.dart';

/// Full end-to-end Audio-to-Tab transcription from mono floating-point PCM in `[-1, 1]`.
AudioTabResult transcribeAudioToTab(
  Float64List pcm, {
  AudioTabOptions options = const AudioTabOptions(),
}) {
  final sr = options.sampleRate > 0 ? options.sampleRate : 22050;
  final duration = pcm.isEmpty ? 0.0 : pcm.length / sr;
  final tuning = tunings[options.tuningId] ?? tunings['guitar']!;
  if (pcm.length < 1024) {
    return AudioTabResult(
      notes: const [],
      bpm: options.bpmOverride ?? 100.0,
      duration: duration,
      tuningId: tuning.id,
      capo: options.capo,
      mode: options.mode,
      position: options.position,
      unplacedCount: 0,
    );
  }

  final normalized = _normalizePcm(pcm);
  final onsets = detectAudioOnsets(
    normalized,
    sampleRate: sr,
    sensitivity: options.sensitivity,
  );
  final bpm = options.bpmOverride ?? estimateBpmFromOnsets(onsets);

  final rawNotes = options.mode == TabTranscriptionMode.polyphonic
      ? transcribePolyphonicNotes(
          normalized,
          sampleRate: sr,
          onsets: onsets,
          tuning: tuning,
          sensitivity: options.sensitivity,
        )
      : _transcribeYinMelody(
          normalized,
          sampleRate: sr,
          onsets: onsets,
          tuning: tuning,
          sensitivity: options.sensitivity,
        );

  final shifted = [
    for (final n in rawNotes)
      RawTranscribedNote(
        start: n.start,
        dur: n.dur,
        midi: n.midi + options.octaveShift * 12,
        confidence: n.confidence,
        onsetCertain: n.onsetCertain,
      ),
  ];

  final optimized = optimizeTabFingering(
    shifted,
    tuning: tuning,
    capo: options.capo,
    position: options.position,
  );
  final withTech = detectTabTechniques(optimized.notes);

  return AudioTabResult(
    notes: withTech,
    bpm: bpm,
    duration: math.max(
      duration,
      withTech.isEmpty ? 0.0 : withTech.last.start + withTech.last.dur,
    ),
    tuningId: tuning.id,
    capo: options.capo,
    mode: options.mode,
    position: options.position,
    unplacedCount: optimized.unplaced,
  );
}

Float64List _normalizePcm(Float64List pcm) {
  var peak = 0.0;
  for (var i = 0; i < pcm.length; i++) {
    final a = pcm[i].abs();
    if (a > peak) peak = a;
  }
  if (peak < 1e-6) return Float64List(pcm.length);
  if (peak >= 0.65 && peak <= 1.0) return pcm;
  final scale = 0.92 / peak;
  final out = Float64List(pcm.length);
  for (var i = 0; i < pcm.length; i++) {
    out[i] = pcm[i] * scale;
  }
  return out;
}

/// Log-compressed spectral-flux onset detector (512-sample Hann window, 128-sample hop = 5.8ms).
List<double> detectAudioOnsets(
  Float64List pcm, {
  int sampleRate = 22050,
  double sensitivity = 0.55,
}) {
  const win = 512;
  const hop = 128;
  if (pcm.length < win * 3) return const [];

  final fft = RealFft(win);
  final hann = Float64List(win);
  for (var i = 0; i < win; i++) {
    hann[i] = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / (win - 1)));
  }

  final re = Float64List(win);
  final im = Float64List(win);
  final prev = Float64List(win ~/ 2);
  final flux = <double>[];
  final rmsList = <double>[];
  var frameIdx = 0;

  for (var start = 0; start + win <= pcm.length; start += hop) {
    var energy = 0.0;
    for (var i = 0; i < win; i++) {
      final s = pcm[start + i];
      energy += s * s;
      re[i] = s * hann[i];
      im[i] = 0.0;
    }
    rmsList.add(math.sqrt(energy / win));
    fft.transform(re, im);

    var sum = 0.0;
    for (var k = 1; k < win ~/ 2; k++) {
      final mag = math.log(1.0 + 20.0 * math.sqrt(re[k] * re[k] + im[k] * im[k]));
      if (frameIdx > 0) {
        final diff = mag - prev[k];
        if (diff > 0) sum += diff;
      }
      prev[k] = mag;
    }
    if (frameIdx > 0) flux.add(sum);
    frameIdx++;
  }
  if (flux.length < 4) return const [];

  final smooth = Float64List(flux.length);
  for (var i = 0; i < flux.length; i++) {
    final a = flux[math.max(0, i - 1)];
    final b = flux[i];
    final c = flux[math.min(flux.length - 1, i + 1)];
    smooth[i] = (a + 2.0 * b + c) * 0.25;
  }

  final hopSec = hop / sampleRate;
  final halfWin = math.max(3, (0.14 / hopSec).round());
  final minGap = math.max(1, (0.065 / hopSec).round());
  final mult = 1.85 - sensitivity.clamp(0.0, 1.0) * 0.65;
  final rmsFloor = 0.025 - sensitivity.clamp(0.0, 1.0) * 0.015;

  final peaks = <int>[];
  for (var i = 1; i < smooth.length - 1; i++) {
    final cur = smooth[i];
    if (cur < smooth[i - 1] || cur < smooth[i + 1] || cur <= 0.15) continue;
    final frameRms = rmsList[math.min(i + 1, rmsList.length - 1)];
    if (frameRms < rmsFloor) continue;

    var sum = 0.0;
    var n = 0;
    for (var k = math.max(0, i - halfWin); k <= math.min(smooth.length - 1, i + halfWin); k++) {
      sum += smooth[k];
      n++;
    }
    final localMean = n > 0 ? sum / n : 0.0;
    if (cur < localMean * mult + 0.12) continue;

    if (peaks.isNotEmpty && i - peaks.last < minGap) {
      if (cur > smooth[peaks.last]) peaks[peaks.length - 1] = i;
      continue;
    }
    peaks.add(i);
  }
  return [for (final p in peaks) (p + 1) * hopSec];
}

/// Estimates a playable BPM in `[68, 168]` from inter-onset intervals.
double estimateBpmFromOnsets(List<double> onsets) {
  if (onsets.length < 4) return 100.0;
  final hist = <int, double>{};
  for (var i = 0; i < onsets.length; i++) {
    for (var j = i + 1; j < math.min(onsets.length, i + 6); j++) {
      final dt = onsets[j] - onsets[i];
      if (dt < 0.15 || dt > 1.8) continue;
      var bpm = 60.0 / dt;
      while (bpm < 68) {
        bpm *= 2;
      }
      while (bpm > 168) {
        bpm *= 0.5;
      }
      final bin = bpm.round();
      final weight = 1.0 / (j - i);
      for (var d = -1; d <= 1; d++) {
        hist[bin + d] = (hist[bin + d] ?? 0.0) + (d == 0 ? weight : weight * 0.4);
      }
    }
  }
  if (hist.isEmpty) return 100.0;
  var bestBpm = 100;
  var bestScore = -1.0;
  hist.forEach((b, sc) {
    if (sc > bestScore) {
      bestScore = sc;
      bestBpm = b;
    }
  });
  return bestBpm.toDouble();
}

/// YIN (CMNDF) monophonic pitch tracker with 3-frame median smoothing, onset-driven
/// repeated-note splitting, and conservative octave-spike folding.
List<RawTranscribedNote> _transcribeYinMelody(
  Float64List pcm, {
  required int sampleRate,
  required List<double> onsets,
  required Tuning tuning,
  required double sensitivity,
}) {
  const win = 2048;
  const halfW = win ~/ 2;
  const hop = 384;
  final hopSec = hop / sampleRate;

  final lowMidi = tuning.strings.reduce(math.min) - 12;
  final highMidi = tuning.strings.reduce(math.max) + tuning.maxFret + 12;
  final minHz = math.max(38.0, 440.0 * math.pow(2, (lowMidi - 69) / 12.0));
  final maxHz = math.min(1400.0, 440.0 * math.pow(2, (highMidi - 69) / 12.0));
  final minLag = math.max(4, (sampleRate / maxHz).floor());
  final maxLag = math.min(halfW - 2, (sampleRate / minHz).ceil());

  final rmsFloor = 0.022 - sensitivity.clamp(0.0, 1.0) * 0.014;
  final yinThresh = 0.16 + sensitivity.clamp(0.0, 1.0) * 0.12;

  final rawMidi = <int>[];
  final rawConf = <double>[];
  final diffBuf = Float64List(maxLag + 2);
  final cmndf = Float64List(maxLag + 2);

  for (var start = 0; start + win <= pcm.length; start += hop) {
    var sq = 0.0;
    for (var i = 0; i < halfW; i++) {
      final s = pcm[start + i];
      sq += s * s;
    }
    if (math.sqrt(sq / halfW) < rmsFloor) {
      rawMidi.add(-1);
      rawConf.add(0.0);
      continue;
    }
    final est = _yinFrame(pcm, start, halfW, minLag, maxLag, sampleRate, yinThresh, diffBuf, cmndf);
    if (est == null) {
      rawMidi.add(-1);
      rawConf.add(0.0);
    } else {
      final exact = 69.0 + 12.0 * (math.log(est.hz / 440.0) / math.ln2);
      rawMidi.add(exact.round());
      rawConf.add(est.confidence);
    }
  }
  if (rawMidi.isEmpty) return const [];

  final smoothMidi = List<int>.from(rawMidi);
  for (var i = 1; i < rawMidi.length - 1; i++) {
    final a = rawMidi[i - 1], b = rawMidi[i], c = rawMidi[i + 1];
    if (a >= 0 && b >= 0 && c >= 0 && a == c && b != a) smoothMidi[i] = a;
  }

  final notes = <RawTranscribedNote>[];
  var onsetIdx = 0;
  var runMidi = -1;
  var runStart = 0.0;
  var runEnd = 0.0;
  var runConfSum = 0.0;
  var runCount = 0;
  var runCertain = false;

  void flushRun() {
    if (runMidi < 0 || runCount == 0) return;
    final dur = runEnd - runStart;
    if (dur >= 0.065) {
      notes.add(RawTranscribedNote(
        start: runStart,
        dur: dur,
        midi: runMidi,
        confidence: (runConfSum / runCount).clamp(0.0, 1.0),
        onsetCertain: runCertain,
      ));
    }
    runMidi = -1;
    runCount = 0;
  }

  for (var i = 0; i < smoothMidi.length; i++) {
    final t = i * hopSec;
    final m = smoothMidi[i];
    if (m < 0) {
      flushRun();
      continue;
    }

    double? hitOnset;
    while (onsetIdx < onsets.length && onsets[onsetIdx] < t - 0.03) {
      onsetIdx++;
    }
    if (onsetIdx < onsets.length && (onsets[onsetIdx] - t).abs() <= 0.045) {
      hitOnset = onsets[onsetIdx];
    }

    final samePitch = runMidi == m && (t - runEnd) <= 0.05;
    final reArticulated = samePitch && hitOnset != null && (hitOnset - runStart) >= 0.085;

    if (samePitch && !reArticulated) {
      runEnd = t + hopSec;
      runConfSum += rawConf[i];
      runCount++;
    } else {
      flushRun();
      runMidi = m;
      runStart = hitOnset ?? t;
      runEnd = math.max(runStart + hopSec, t + hopSec);
      runConfSum = rawConf[i];
      runCount = 1;
      runCertain = hitOnset != null;
      if (hitOnset != null) onsetIdx++;
    }
  }
  flushRun();

  return _foldIsolatedOctaveGlitches(notes);
}

({double hz, double confidence})? _yinFrame(
  Float64List pcm,
  int start,
  int halfW,
  int minLag,
  int maxLag,
  int sampleRate,
  double threshold,
  Float64List d,
  Float64List cmndf,
) {
  d[0] = 0.0;
  cmndf[0] = 1.0;
  var runningSum = 0.0;

  for (var tau = 1; tau <= maxLag; tau++) {
    var sum = 0.0;
    final step = tau > 110 ? 2 : 1;
    for (var j = 0; j < halfW; j += step) {
      final diff = pcm[start + j] - pcm[start + j + tau];
      sum += diff * diff;
    }
    if (step == 2) sum *= 2.0;
    d[tau] = sum;
    runningSum += sum;
    cmndf[tau] = runningSum > 1e-12 ? (sum * tau / runningSum) : 1.0;
  }

  var bestTau = -1;
  for (var tau = minLag; tau <= maxLag; tau++) {
    if (cmndf[tau] < threshold) {
      while (tau + 1 <= maxLag && cmndf[tau + 1] < cmndf[tau]) {
        tau++;
      }
      bestTau = tau;
      break;
    }
  }
  if (bestTau < 0) return null;

  var refined = bestTau.toDouble();
  if (bestTau > minLag && bestTau < maxLag) {
    final s0 = cmndf[bestTau - 1], s1 = cmndf[bestTau], s2 = cmndf[bestTau + 1];
    final denom = s0 - 2.0 * s1 + s2;
    if (denom.abs() > 1e-12) {
      final delta = 0.5 * (s0 - s2) / denom;
      if (delta.abs() < 1.0) refined += delta;
    }
  }
  if (refined <= 0) return null;
  return (hz: sampleRate / refined, confidence: (1.0 - cmndf[bestTau]).clamp(0.0, 1.0));
}

List<RawTranscribedNote> _foldIsolatedOctaveGlitches(List<RawTranscribedNote> notes) {
  if (notes.length < 3) return notes;
  final out = List<RawTranscribedNote>.from(notes);
  for (var i = 1; i < out.length - 1; i++) {
    final prev = out[i - 1].midi;
    final next = out[i + 1].midi;
    if ((prev - next).abs() > 5) continue;
    final anchor = (prev + next) * 0.5;
    final cur = out[i].midi;
    if ((cur - anchor).abs() <= 9) continue;
    var best = cur;
    var bestDist = (cur - anchor).abs();
    for (final oct in const [-12, 12]) {
      final cand = cur + oct;
      final dist = (cand - anchor).abs();
      if (dist + 1.5 < bestDist) {
        best = cand;
        bestDist = dist;
      }
    }
    if (best != cur) {
      out[i] = RawTranscribedNote(
        start: out[i].start,
        dur: out[i].dur,
        midi: best,
        confidence: out[i].confidence,
        onsetCertain: out[i].onsetCertain,
      );
    }
  }
  return out;
}
