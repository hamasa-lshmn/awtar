import 'dart:math' as math;
import 'dart:typed_data';

const pcNames = [
  'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B',
];

int pitchClassOf(String chord) {
  final m = RegExp(r'^([A-G][#b]?)').firstMatch(chord);
  if (m == null) return 0;
  const flat = [
    'C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B',
  ];
  final name = m.group(1)!;
  var i = pcNames.indexOf(name);
  if (i >= 0) return i;
  i = flat.indexOf(name);
  return i >= 0 ? i : 0;
}

/// Whether [pc] is one of the notes of [chord] — the third, the fifth or the seventh.
bool isChordToneOf(int root, String chord, int pc) {
  final quality =
      chord.replaceFirst(RegExp(r'^[A-G][#b]?'), '').split('/').first;
  final intervals = switch (quality) {
    'm' => [3, 7],
    'dim' => [3, 6],
    'aug' => [4, 8],
    '7' => [4, 7, 10],
    'maj7' => [4, 7, 11],
    'm7' => [3, 7, 10],
    _ => [4, 7],
  };
  return intervals.any((i) => (root + i) % 12 == pc);
}

String nameOf(int pc) => pcNames[pc % 12];

/// In-place iterative radix-2 FFT.
class RealFft {
  RealFft(int n) : _n = n {
    _rev = Int32List(n);
    var bits = 0;
    while ((1 << bits) < n) {
      bits++;
    }
    for (var i = 0; i < n; i++) {
      var r = 0;
      for (var b = 0; b < bits; b++) {
        if ((i & (1 << b)) != 0) r |= 1 << (bits - 1 - b);
      }
      _rev[i] = r;
    }
  }

  final int _n;
  late final Int32List _rev;

  void transform(Float64List re, Float64List im) {
    for (var i = 0; i < _n; i++) {
      final j = _rev[i];
      if (j > i) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }
    for (var len = 2; len <= _n; len <<= 1) {
      final ang = -2 * math.pi / len;
      final wRe = math.cos(ang);
      final wIm = math.sin(ang);
      for (var i = 0; i < _n; i += len) {
        var curRe = 1.0;
        var curIm = 0.0;
        for (var k = 0; k < len ~/ 2; k++) {
          final uRe = re[i + k];
          final uIm = im[i + k];
          final vRe =
              re[i + k + len ~/ 2] * curRe - im[i + k + len ~/ 2] * curIm;
          final vIm =
              re[i + k + len ~/ 2] * curIm + im[i + k + len ~/ 2] * curRe;
          re[i + k] = uRe + vRe;
          im[i + k] = uIm + vIm;
          re[i + k + len ~/ 2] = uRe - vRe;
          im[i + k + len ~/ 2] = uIm - vIm;
          final nextRe = curRe * wRe - curIm * wIm;
          curIm = curRe * wIm + curIm * wRe;
          curRe = nextRe;
        }
      }
    }
  }
}
