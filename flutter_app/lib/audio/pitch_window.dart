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

/// Normalised autocorrelation pitch estimate, 70–400 Hz.
///
/// Top-level so the test can run the same estimator the tuner runs, on the same windows the
/// capture assembles. Both segments' energies normalise the correlation, and the first lag that
/// comes within 10% of the strongest one wins: taking the global maximum instead let a low string
/// lock onto a longer lag and read 82.41 Hz as 76.9, which is a tuner that tunes the guitar flat.
double? estimatePitch(Int16List s, int sampleRate) {
  final n = math.min(s.length, 4096);
  if (n < 1024) return null;
  const minHz = 70.0;
  const maxHz = 400.0;
  final minLag = (sampleRate / maxHz).floor();
  final maxLag = (sampleRate / minHz).ceil();
  if (maxLag >= n) return null;

  // remove the DC offset, or a biased input correlates with itself at every lag
  var mean = 0.0;
  for (var i = 0; i < n; i++) {
    mean += s[i];
  }
  mean /= n;
  final a = Float64List(n);
  for (var i = 0; i < n; i++) {
    a[i] = s[i] - mean;
  }

  final corr = Float64List(maxLag + 2);
  for (var lag = minLag; lag <= maxLag; lag++) {
    var num = 0.0;
    var e0 = 0.0;
    var e1 = 0.0;
    for (var i = 0; i + lag < n; i++) {
      final x = a[i];
      final y = a[i + lag];
      num += x * y;
      e0 += x * x;
      e1 += y * y;
    }
    final denom = math.sqrt(e0 * e1);
    corr[lag] = denom > 1e-9 ? num / denom : 0;
  }

  var best = 0.0;
  for (var lag = minLag; lag <= maxLag; lag++) {
    if (corr[lag] > best) best = corr[lag];
  }
  if (best < 0.35) return null;

  // the first strong peak, not the strongest: a sub-harmonic scores as well as the period itself
  final floor = best * 0.9;
  var bestLag = -1;
  for (var lag = minLag + 1; lag < maxLag; lag++) {
    if (corr[lag] >= floor && corr[lag] >= corr[lag - 1] && corr[lag] >= corr[lag + 1]) {
      bestLag = lag;
      break;
    }
  }
  if (bestLag < 0) {
    for (var lag = minLag; lag <= maxLag; lag++) {
      if (corr[lag] == best) {
        bestLag = lag;
        break;
      }
    }
  }
  if (bestLag < 0) return null;

  // parabolic refinement around the peak
  var refined = bestLag.toDouble();
  final c0 = corr[bestLag - 1];
  final c1 = corr[bestLag];
  final c2 = corr[bestLag + 1];
  final denom = c0 - 2 * c1 + c2;
  if (denom.abs() > 1e-9) refined += 0.5 * (c0 - c2) / denom;
  if (refined <= 0) return null;
  return sampleRate / refined;
}
