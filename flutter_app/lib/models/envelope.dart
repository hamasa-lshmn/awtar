import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Per-frame loudness and brightness of the bundled demo clip, computed offline from the
/// real audio at 11.6 ms resolution (~86 frames per second).
///
/// The app reads these instead of running a live analyser on the phone, so the visuals react
/// to the actual signal from the first frame and stay smooth on a mid-range device. On-device
/// analysis replaces this only when it is measured at 60 fps.
class Envelope {
  const Envelope({
    required this.hopSeconds,
    required this.rms,
    required this.centroid,
    required this.low,
  });

  final double hopSeconds;
  final List<double> rms; // 0..1 loudness
  final List<double> centroid; // 0..1 brightness
  final List<double> low; // 0..1 share of energy below 200 Hz

  static Future<Envelope> loadAsset(String path) async {
    final raw = await rootBundle.loadString(path);
    return Envelope.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  factory Envelope.fromJson(Map<String, dynamic> json) => Envelope(
        hopSeconds: (json['hopSeconds'] as num).toDouble(),
        rms: (json['rms'] as List).map((e) => (e as num).toDouble()).toList(),
        centroid: (json['centroid'] as List).map((e) => (e as num).toDouble()).toList(),
        low: (json['low'] as List).map((e) => (e as num).toDouble()).toList(),
      );

  Map<String, dynamic> toJson({int maxPoints = 600}) {
    if (rms.length <= maxPoints || maxPoints <= 0) {
      double d3(double v) => double.parse(v.toStringAsFixed(3));
      return {
        'hopSeconds': hopSeconds,
        'rms': rms.map(d3).toList(),
        'centroid': centroid.map(d3).toList(),
        'low': low.map(d3).toList(),
      };
    }
    // Downsample evenly for compact recent-song storage while keeping the envelope duration exact.
    final step = rms.length / maxPoints;
    double d3(double v) => double.parse(v.toStringAsFixed(3));
    final sRms = <double>[];
    final sCen = <double>[];
    final sLow = <double>[];
    for (var i = 0; i < maxPoints; i++) {
      final idx = (i * step).floor().clamp(0, rms.length - 1);
      sRms.add(d3(rms[idx]));
      sCen.add(d3(idx < centroid.length ? centroid[idx] : 0.0));
      sLow.add(d3(idx < low.length ? low[idx] : 0.5));
    }
    return {
      'hopSeconds': hopSeconds * step,
      'rms': sRms,
      'centroid': sCen,
      'low': sLow,
    };
  }

  int _index(double seconds) {
    if (rms.isEmpty || hopSeconds <= 0) return -1;
    final i = (seconds / hopSeconds).floor();
    if (i < 0) return 0;
    if (i >= rms.length) return rms.length - 1;
    return i;
  }

  /// Linear interpolation between frames so the visuals do not step at 86 fps.
  double _lerp(List<double> values, double seconds) {
    if (values.isEmpty || hopSeconds <= 0) return 0;
    final raw = seconds / hopSeconds;
    final i = raw.floor().clamp(0, values.length - 1);
    final j = (i + 1).clamp(0, values.length - 1);
    final t = (raw - i).clamp(0.0, 1.0);
    return values[i] * (1 - t) + values[j] * t;
  }

  double rmsAt(double seconds) => _lerp(rms, seconds);
  double centroidAt(double seconds) => _lerp(centroid, seconds);
  double lowAt(double seconds) => _lerp(low, seconds);

  /// Peak of the last [window] seconds, used to make the string react to the attack.
  double peakRms(double seconds, {double window = 0.12}) {
    if (rms.isEmpty || hopSeconds <= 0) return 0.0;
    final start = _index(seconds - window);
    final end = _index(seconds);
    if (start < 0 || end < 0) return 0.0;
    var m = 0.0;
    for (var i = start; i <= end; i++) {
      if (rms[i] > m) m = rms[i];
    }
    return m;
  }
}
