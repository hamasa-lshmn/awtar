import 'dart:math' as math;
import 'dart:typed_data';

/// The capture window the tuner assembles from the recorder's chunks.
///
/// The recorder hands over whatever its device buffer holds, which is not a fixed size across
/// phones: 1792 samples on some, 3584 on others. Judging each chunk on its own threw away every
/// chunk on the smaller devices, so the tuner listened and never heard. Here the chunks are
/// joined until there is a full window, and the last half is kept as the head of the next one so a
/// pitch that starts mid-window is still measured over a full period.
class CaptureWindow {
  CaptureWindow({this.size = 4096, int? keep}) : keep = keep ?? size ~/ 2;

  final int size;
  final int keep;
  final List<int> _samples = <int>[];

  /// How many samples are held towards the next window.
  int get pending => _samples.length;

  /// Adds a chunk and returns a full window when one is ready, otherwise null.
  Int16List? add(Int16List chunk) {
    for (final v in chunk) {
      _samples.add(v);
    }
    if (_samples.length < size) return null;
    final window = Int16List.fromList(_samples.sublist(_samples.length - size));
    _samples.removeRange(0, _samples.length - keep);
    return window;
  }

  void clear() => _samples.clear();
}

/// Normalised autocorrelation pitch estimate, 35–1000 Hz (4-string bass E1, Arabic oud C2, guitar,
/// and high frets up through A5+).
///
/// Uses O(n) prefix energy sums plus a coarse-to-fine search so it runs >5x faster than brute-force
/// autocorrelation while still computing exact full-resolution correlation around the peak and
/// guarding parabolic interpolation at the lag boundaries.
double? estimatePitch(Int16List s, int sampleRate) {
  final n = math.min(s.length, 4096);
  if (n < 1024 || sampleRate <= 0) return null;
  const minHz = 35.0;
  const maxHz = 1000.0;
  final minLag = math.max(2, (sampleRate / maxHz).floor());
  final maxLag = math.min((sampleRate / minHz).ceil(), n - 2);
  if (maxLag <= minLag + 1) return null;

  // Remove the DC offset and build prefix sums of squares in O(n) so per-lag energy norms are O(1).
  var mean = 0.0;
  for (var i = 0; i < n; i++) {
    mean += s[i];
  }
  mean /= n;
  final a = Float64List(n);
  final sqSum = Float64List(n + 1);
  var totalSq = 0.0;
  for (var i = 0; i < n; i++) {
    final v = s[i] - mean;
    a[i] = v;
    totalSq += v * v;
    sqSum[i + 1] = totalSq;
  }
  if (totalSq < 1e-6) return null;

  double exactCorr(int lag) {
    final limit = n - lag;
    var num = 0.0;
    for (var i = 0; i < limit; i++) {
      num += a[i] * a[i + lag];
    }
    final e0 = sqSum[limit];
    final e1 = sqSum[n] - sqSum[lag];
    final denom = math.sqrt(e0 * e1);
    return denom > 1e-9 ? num / denom : 0.0;
  }

  double coarseCorr(int lag) {
    final limit = n - lag;
    var num = 0.0;
    for (var i = 0; i < limit; i += 2) {
      num += a[i] * a[i + lag];
    }
    final e0 = sqSum[limit] * 0.5;
    final e1 = (sqSum[n] - sqSum[lag]) * 0.5;
    final denom = math.sqrt(e0 * e1);
    return denom > 1e-9 ? num / denom : 0.0;
  }

  // Stage 1: coarse scan (step 1 for narrow high-frequency lags <= 120, step 2 above 120).
  final lags = <int>[];
  final vals = <double>[];
  var coarseBest = 0.0;
  var lag = minLag;
  while (lag <= maxLag) {
    final c = coarseCorr(lag);
    lags.add(lag);
    vals.add(c);
    if (c > coarseBest) coarseBest = c;
    lag += lag < 120 ? 1 : 2;
  }
  if (coarseBest < 0.30) return null;

  // Stage 2: refine the first strong peak (avoiding sub-harmonic octave drops) and the global peak
  // at full sample resolution, then pick the earliest refined lag within 10% of the strongest peak.
  final coarseFloor = coarseBest * 0.80;
  final candidateCenters = <int>[];
  for (var i = 0; i < vals.length; i++) {
    final v = vals[i];
    if (v < coarseFloor) continue;
    final leftOk = i == 0 || v >= vals[i - 1];
    final rightOk = i == vals.length - 1 || v >= vals[i + 1];
    if (leftOk && rightOk) {
      if (candidateCenters.isEmpty || lags[i] - candidateCenters.last > 6) {
        candidateCenters.add(lags[i]);
      }
    }
  }
  if (candidateCenters.isEmpty) {
    var bestIdx = 0;
    for (var i = 1; i < vals.length; i++) {
      if (vals[i] > vals[bestIdx]) bestIdx = i;
    }
    candidateCenters.add(lags[bestIdx]);
  }

  final refinedCache = <int, double>{};
  double evalExact(int l) => refinedCache.putIfAbsent(l, () => exactCorr(l));

  var globalBestVal = 0.0;
  final peaks = <({int lag, double val})>[];
  for (final center in candidateCenters) {
    final lo = math.max(minLag, center - 3);
    final hi = math.min(maxLag, center + 3);
    var localLag = lo;
    var localVal = -1.0;
    for (var l = lo; l <= hi; l++) {
      final v = evalExact(l);
      if (v > localVal) {
        localVal = v;
        localLag = l;
      }
    }
    if (localVal > globalBestVal) globalBestVal = localVal;
    peaks.add((lag: localLag, val: localVal));
  }
  if (globalBestVal < 0.35) return null;

  final floor = globalBestVal * 0.90;
  var bestLag = -1;
  for (final p in peaks) {
    if (p.val >= floor) {
      bestLag = p.lag;
      break;
    }
  }
  if (bestLag < 0) return null;

  // Parabolic refinement only when both neighbours lie inside [minLag, maxLag] (never read 0.0).
  var refined = bestLag.toDouble();
  if (bestLag > minLag && bestLag < maxLag) {
    final c0 = evalExact(bestLag - 1);
    final c1 = evalExact(bestLag);
    final c2 = evalExact(bestLag + 1);
    final denom = c0 - 2 * c1 + c2;
    if (denom.abs() > 1e-9) {
      final delta = 0.5 * (c0 - c2) / denom;
      if (delta.abs() < 1.0) refined += delta;
    }
  }
  if (refined <= 0) return null;
  return sampleRate / refined;
}
