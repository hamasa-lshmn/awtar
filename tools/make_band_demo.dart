// A strummed piece for the band screen: real chords, real attacks, real top line, all from one clip.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';
import '../flutter_app/lib/audio/melody.dart';

void main(List<String> args) {
  final path = args.isEmpty ? '/tmp/guitar/andalusian_Am.wav' : args[0];
  final pcm = decodeWav(File(path).readAsBytesSync());
  if (pcm == null) {
    stderr.writeln('cannot decode $path');
    exit(1);
  }
  final result = Analyzer().analyse(pcm);
  final analysis = {
    'id': 'band-demo',
    'title': 'كليب الفرقة',
    'duration': result.duration,
    'bpm': result.bpm,
    'tempoStable': true,
    'tempoConfidence': 0.7,
    'beats': result.beats,
    'bars': [
      for (final b in result.bars)
        {
          'index': b.index,
          'start': b.start,
          'end': b.end,
          'chord': b.chord,
          'confidence': b.confidence,
          'chords': [
            for (final c in b.segments)
              {'start': c.start, 'end': c.end, 'chord': c.chord, 'confidence': c.confidence}
          ],
        }
    ],
    'key': {'name': result.keyName, 'confidence': 'medium'},
    'sections': [
      for (final s in result.sections) {'label': s.label, 'start': s.start, 'end': s.end}
    ],
    'maqam': const [],
    'note': 'كليب مسجّل',
  };
  File('flutter_app/assets/demo/band_analysis.json').writeAsStringSync(jsonEncode(analysis));

  // the loudness and brightness curves the cards read, from the same clip
  final spectra = Analyzer().spectra(pcm);
  final hop = 512 / 22050;
  final binHz = 22050 / 2048;
  final rms = <double>[];
  final centroid = <double>[];
  final low = <double>[];
  for (final mag in spectra) {
    var energy = 0.0;
    var weighted = 0.0;
    var below = 0.0;
    for (var k = 1; k < mag.length; k++) {
      final p = mag[k] * mag[k];
      energy += p;
      weighted += p * k * binHz;
      if (k * binHz < 200) below += p;
    }
    final total = energy == 0 ? 1.0 : energy;
    rms.add((energy / mag.length).abs() <= 0 ? 0 : (energy / mag.length) / 400);
    centroid.add(((weighted / total) / 8000).clamp(0.0, 1.0));
    low.add((below / total).clamp(0.0, 1.0));
  }
  final peak = rms.fold<double>(1e-9, (a, b) => a > b ? a : b);
  File('flutter_app/assets/demo/band_env.json').writeAsStringSync(jsonEncode({
    'hopSeconds': hop,
    'frames': rms.length,
    'rms': [for (final v in rms) v / peak],
    'centroid': centroid,
    'low': low,
  }));

  final melody = transcribeMelody(pcm);
  File('flutter_app/assets/demo/band_melody.json').writeAsStringSync(jsonEncode({
    'source': path,
    'notes': [
      for (final n in melody) {'start': n.start, 'dur': n.dur, 'midi': n.midi}
    ],
  }));
  stdout.writeln('bpm ${result.bpm.toStringAsFixed(1)}, bars ${result.bars.length}, '
      'beats ${result.beats.length}, melody ${melody.length}, env frames ${rms.length}');
}
