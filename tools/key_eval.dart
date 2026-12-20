// Which way of naming the key works on real guitar? Measured, not guessed.
//
//   dart run tools/key_eval.dart <audio_dir> <ann_dir> [holdout]
//
// Corpus: GuitarSet (Zenodo 3371780, CC BY 4.0), audio_mono-mic accompaniment takes, 180 files,
// key_mode from the instructed JAMS. Player 05 is held out and reported separately.
//
// Variants, all scored over 24 keys (12 roots x major/minor):
//   app      the pipeline's own answer, as it ships
//   kk       Krumhansl-Kessler profiles on the mean chroma (what the pipeline does, rebuilt here)
//   kk+bass  the same, with a bass chroma added at a weight
//   temp     Temperley/Kostka-Payne profiles, bass weighted
//   bb       Bellman-Budge profiles, bass weighted
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../flutter_app/lib/analysis/pipeline.dart';

const kkMajor = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88];
const kkMinor = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17];
const tempMajor = [5.0, 2.0, 3.5, 2.0, 4.5, 4.0, 2.0, 4.5, 2.0, 3.5, 1.5, 4.0];
const tempMinor = [5.0, 2.0, 3.5, 4.5, 2.0, 4.0, 2.0, 4.5, 3.5, 2.0, 1.5, 4.0];
const bbMajor = [16.80, 0.86, 12.95, 1.41, 7.49, 10.13, 0.52, 13.07, 0.61, 6.05, 7.46, 3.32];
const bbMinor = [18.16, 0.69, 12.99, 2.62, 5.73, 9.01, 1.41, 11.27, 1.31, 11.62, 3.33, 3.58];

const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

int pcOf(String name) {
  const sharp = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  const flat = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
  var i = sharp.indexOf(name);
  if (i >= 0) return i;
  i = flat.indexOf(name);
  return i >= 0 ? i : 0;
}

String rootOf(String chord) => RegExp(r'^[A-G][#b]?').firstMatch(chord)?.group(0) ?? chord;

/// Pearson correlation between the chroma and a profile rotated to a root.
double _corr(Float64List x, List<double> profile, int root) {
  var mx = 0.0, mp = 0.0;
  for (var i = 0; i < 12; i++) {
    mx += x[i];
    mp += profile[i];
  }
  mx /= 12;
  mp /= 12;
  var num = 0.0, dx = 0.0, dp = 0.0;
  for (var i = 0; i < 12; i++) {
    final a = x[(root + i) % 12] - mx;
    final b = profile[i] - mp;
    num += a * b;
    dx += a * a;
    dp += b * b;
  }
  return dx == 0 || dp == 0 ? 0 : num / math.sqrt(dx * dp);
}

(int, bool) bestKey(Float64List chroma, List<double> major, List<double> minor) {
  var best = -2.0;
  var root = 0;
  var isMinor = false;
  for (var r = 0; r < 12; r++) {
    final maj = _corr(chroma, major, r);
    final min = _corr(chroma, minor, r);
    if (maj > best) {
      best = maj;
      root = r;
      isMinor = false;
    }
    if (min > best) {
      best = min;
      root = r;
      isMinor = true;
    }
  }
  return (root, isMinor);
}

void main(List<String> args) {
  final audioDir = Directory(args.isNotEmpty ? args[0] : '/tmp/gs/audio');
  final annDir = Directory(args.length > 1 ? args[1] : '/tmp/gs/ann');
  final holdout = args.length > 2 ? args[2] : '05';

  final files = audioDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('_comp_mic.wav'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  final variants = ['app', 'kk', 'kk+bass', 'temp', 'bb'];
  final rootHits = {for (final v in variants) v: 0};
  final modeHits = {for (final v in variants) v: 0};
  final hRoot = {for (final v in variants) v: 0};
  final hMode = {for (final v in variants) v: 0};
  var n = 0, hn = 0;
  final rows = <String>[];

  for (final f in files) {
    final base = f.uri.pathSegments.last.replaceAll('_mic.wav', '');
    final jams = File('${annDir.path}/$base.jams');
    if (!jams.existsSync()) continue;
    final raw = jsonDecode(jams.readAsStringSync()) as Map<String, dynamic>;
    final anns = (raw['annotations'] as List).cast<Map<String, dynamic>>();
    final keyAnn = anns.firstWhere((a) => a['namespace'] == 'key_mode', orElse: () => {});
    if (keyAnn.isEmpty) continue;
    final want = (keyAnn['data'] as List).first['value'].toString(); // "Eb:major"
    final wantRoot = pcOf(want.split(':')[0]);
    final wantMinor = want.split(':').last.startsWith('min');

    final pcm = decodeWav(f.readAsBytesSync());
    if (pcm == null) continue;
    final analyzer = Analyzer();
    final spectra = analyzer.spectra(pcm);
    final chroma = Float64List(12);
    final bass = Float64List(12);
    for (final frame in spectra) {
      final half = frame.length ~/ 2;
      for (var k = 1; k < half; k++) {
        final freq = k * analyzer.sampleRate / analyzer.win;
        if (freq < 65 || freq > 2000) continue;
        final mag = frame[k];
        if (mag <= 0) continue;
        final midi = 69 + 12 * (math.log(freq / 440.0) / math.ln2);
        final pc = (midi.round() + 1200) % 12;
        chroma[pc] += mag;
        if (freq <= 260) bass[pc] += mag;
      }
    }
    final result = analyzer.analyse(pcm);
    final appRoot = pcOf(rootOf(result.keyName));
    final appMinor = result.keyName.contains('minor');

    final withBass = Float64List(12);
    for (var i = 0; i < 12; i++) {
      withBass[i] = chroma[i] + 0.5 * bass[i];
    }
    final kk = bestKey(chroma, kkMajor, kkMinor);
    final kkB = bestKey(withBass, kkMajor, kkMinor);
    final temp = bestKey(withBass, tempMajor, tempMinor);
    final bb = bestKey(withBass, bbMajor, bbMinor);

    final got = <String, (int, bool)>{
      'app': (appRoot, appMinor),
      'kk': kk,
      'kk+bass': kkB,
      'temp': temp,
      'bb': bb,
    };
    final isH = base.startsWith(holdout);
    n++;
    if (isH) hn++;
    for (final v in variants) {
      final g = got[v]!;
      if (g.$1 == wantRoot) {
        rootHits[v] = rootHits[v]! + 1;
        if (isH) hRoot[v] = hRoot[v]! + 1;
      }
      if (g.$1 == wantRoot && g.$2 == wantMinor) {
        modeHits[v] = modeHits[v]! + 1;
        if (isH) hMode[v] = hMode[v]! + 1;
      }
    }
    rows.add([base, want, result.keyName, ...variants.map((v) => '${names[got[v]!.$1]} ${got[v]!.$2 ? "minor" : "major"}'), isH ? 'holdout' : 'dev'].join(','));
  }

  File('/tmp/key_rows.csv').writeAsStringSync(
      'file,want,app,${variants.join(",")},set\n${rows.join('\n')}\n');

  String pct(int a, int b) => b == 0 ? '-' : '${(100 * a / b).toStringAsFixed(1)}%';
  stdout.writeln('GuitarSet (CC BY 4.0), audio_mono-mic accompaniment takes, $n files; key_mode from '
      'the instructed JAMS.');
  stdout.writeln('variant    root (all)   root+mode (all)   root (held out $hn)   root+mode (held out)');
  for (final v in variants) {
    stdout.writeln('${v.padRight(10)} ${pct(rootHits[v]!, n).padLeft(10)}   '
        '${pct(modeHits[v]!, n).padLeft(14)}   ${pct(hRoot[v]!, hn).padLeft(16)}   '
        '${pct(hMode[v]!, hn).padLeft(18)}');
  }
  stdout.writeln('rows: /tmp/key_rows.csv');
}
