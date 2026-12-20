// Is the key stage broken, or is the chroma under it? And what are the major-third root errors?
//
//   dart run tools/key_ceiling.dart <audio_dir> <ann_dir> [holdout]
//
// Ceiling test: build a chroma from the INSTRUCTED chord sheet - the notes each chord actually
// contains, weighted by how long it sounds - and run the same key stage on it. A clean chroma that
// gives the right key says the stage is sound and the audio chroma is the problem; a clean chroma
// that fails says the stage is broken.
//
// Corpus: GuitarSet (CC BY 4.0), audio_mono-mic accompaniment takes, 180 files, player 05 held out.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../flutter_app/lib/analysis/pipeline.dart';

const kkMajor = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88];
const kkMinor = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17];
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

/// The pitch classes a GuitarSet chord symbol contains.
List<int> pcsOf(String gs) {
  final head = gs.split('/').first;
  final parts = head.split(':');
  final root = pcOf(parts[0]);
  final q = parts.length > 1 ? parts[1] : 'maj';
  const intervals = {
    'maj': [0, 4, 7],
    'min': [0, 3, 7],
    'dim': [0, 3, 6],
    'aug': [0, 4, 8],
    '7': [0, 4, 7, 10],
    'maj7': [0, 4, 7, 11],
    'min7': [0, 3, 7, 10],
    'min6': [0, 3, 7, 9],
    '6': [0, 4, 7, 9],
    'sus2': [0, 2, 7],
    'sus4': [0, 5, 7],
    '9': [0, 4, 7, 10, 2],
    'maj9': [0, 4, 7, 11, 2],
    'min9': [0, 3, 7, 10, 2],
    'dim7': [0, 3, 6, 9],
    'hdim7': [0, 3, 6, 10],
  };
  final iv = intervals[q] ?? intervals['maj']!;
  return [for (final i in iv) (root + i) % 12];
}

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

(int, bool) bestKey(Float64List chroma) {
  var best = -2.0;
  var root = 0;
  var isMinor = false;
  for (var r = 0; r < 12; r++) {
    final maj = _corr(chroma, kkMajor, r);
    final min = _corr(chroma, kkMinor, r);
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

  var n = 0, hn = 0;
  var synthRoot = 0, synthMode = 0, hSynthRoot = 0, hSynthMode = 0;
  var audioRoot = 0, audioMode = 0;
  // the major-third root errors, both directions, and whether the minor third was in the chroma
  var relMajor = 0, relMinor = 0, thirdPresent = 0, thirdAbsent = 0;
  final rows = <String>[];

  for (final f in files) {
    final base = f.uri.pathSegments.last.replaceAll('_mic.wav', '');
    final jams = File('${annDir.path}/$base.jams');
    if (!jams.existsSync()) continue;
    final raw = jsonDecode(jams.readAsStringSync()) as Map<String, dynamic>;
    final anns = (raw['annotations'] as List).cast<Map<String, dynamic>>();
    final keyAnn = anns.firstWhere((a) => a['namespace'] == 'key_mode', orElse: () => {});
    if (keyAnn.isEmpty) continue;
    final want = (keyAnn['data'] as List).first['value'].toString();
    final wantRoot = pcOf(want.split(':')[0]);
    final wantMinor = want.split(':').last.startsWith('min');

    final chordAnns = anns.where((a) => a['namespace'] == 'chord').toList();
    Map<String, dynamic> instructed = chordAnns.last;
    for (final a in chordAnns) {
      final rules = (a['annotation_metadata'] as Map?)?['annotation_rules'] as String? ?? '';
      if (!rules.toLowerCase().contains('transcription')) instructed = a;
    }
    final chart = [
      for (final e in (instructed['data'] as List).cast<Map<String, dynamic>>())
        (time: (e['time'] as num).toDouble(), dur: (e['duration'] as num).toDouble(),
         value: e['value'].toString()),
    ];

    // the ideal chroma: the notes the sheet says are sounding, weighted by how long they sound
    final synth = Float64List(12);
    for (final c in chart) {
      if (c.value == 'N') continue;
      for (final pc in pcsOf(c.value)) {
        synth[pc] += c.dur;
      }
    }
    final sk = bestKey(synth);

    final pcm = decodeWav(f.readAsBytesSync());
    if (pcm == null) continue;
    final analyzer = Analyzer();
    final spectra = analyzer.spectra(pcm);
    final audio = Float64List(12);
    for (final frame in spectra) {
      for (var k = 1; k < frame.length ~/ 2; k++) {
        final freq = k * analyzer.sampleRate / analyzer.win;
        if (freq < 65 || freq > 2000) continue;
        final mag = frame[k];
        if (mag <= 0) continue;
        final midi = 69 + 12 * (math.log(freq / 440.0) / math.ln2);
        audio[(midi.round() + 1200) % 12] += mag;
      }
    }
    final ak = bestKey(audio);

    // ---- major-third root errors: which direction, and was the minor third in the audio?
    final r = analyzer.analyse(pcm);
    for (final bar in r.bars) {
      for (final sg in bar.segments) {
        final mid = (sg.start + sg.end) / 2;
        _C? want2;
        for (final c in chart) {
          if (mid >= c.time && mid < c.time + c.dur) {
            want2 = _C(c.value, c.time, c.dur);
            break;
          }
        }
        if (want2 == null || want2.value == 'N') continue;
        final wRoot = pcOf(want2.value.split('/').first.split(':')[0]);
        final gRoot = pcOf(rootOf(sg.chord));
        if (gRoot == wRoot) continue;
        final iv = (gRoot - wRoot + 12) % 12;
        final chartIsMinor = want2.value.split(':').last.startsWith('min') ||
            want2.value.split(':').last.startsWith('m') && !want2.value.contains('maj');
        if (iv == 4 && chartIsMinor) relMajor++; // Am read as C
        if (iv == 8 && !chartIsMinor) relMinor++; // C read as Am
        if (iv == 4 || iv == 8) {
          // the third of the chart's own chord: minor third for a minor chord, major third otherwise
          final thirdPc = (wRoot + (chartIsMinor ? 3 : 4)) % 12;
          final frameIdx = (mid * analyzer.sampleRate / analyzer.hop).round();
          var third = 0.0, rootBin = 0.0;
          if (frameIdx >= 0 && frameIdx < spectra.length) {
            final frame = spectra[frameIdx];
            for (var k = 1; k < frame.length ~/ 2; k++) {
              final freq = k * analyzer.sampleRate / analyzer.win;
              if (freq < 65 || freq > 2000) continue;
              final midi = 69 + 12 * (math.log(freq / 440.0) / math.ln2);
              final pc = (midi.round() + 1200) % 12;
              if (pc == thirdPc) third += frame[k];
              if (pc == wRoot) rootBin += frame[k];
            }
          }
          if (rootBin > 0 && third > 0.25 * rootBin) {
            thirdPresent++;
          } else {
            thirdAbsent++;
          }
        }
      }
    }

    n++;
    final isH = base.startsWith(holdout);
    if (isH) hn++;
    if (sk.$1 == wantRoot) {
      synthRoot++;
      if (isH) hSynthRoot++;
    }
    if (sk.$1 == wantRoot && sk.$2 == wantMinor) {
      synthMode++;
      if (isH) hSynthMode++;
    }
    if (ak.$1 == wantRoot) audioRoot++;
    if (ak.$1 == wantRoot && ak.$2 == wantMinor) audioMode++;
    rows.add([base, want, '${names[sk.$1]} ${sk.$2 ? "minor" : "major"}',
        '${names[ak.$1]} ${ak.$2 ? "minor" : "major"}', isH ? 'holdout' : 'dev'].join(','));
  }

  File('/tmp/key_ceiling_rows.csv').writeAsStringSync(
      'file,want,key_from_sheet,key_from_audio,set\n${rows.join('\n')}\n');
  String pct(int a, int b) => b == 0 ? '-' : '${(100 * a / b).toStringAsFixed(1)}%';
  stdout.writeln('GuitarSet accompaniment takes, $n files; key_mode from the instructed JAMS.');
  stdout.writeln('key from the SHEET chroma:  root ${pct(synthRoot, n)} ($synthRoot/$n), root+mode '
      '${pct(synthMode, n)}');
  stdout.writeln('key from the AUDIO chroma:  root ${pct(audioRoot, n)}, root+mode ${pct(audioMode, n)}');
  stdout.writeln('held out $hn files - sheet: root ${pct(hSynthRoot, hn)}, root+mode '
      '${pct(hSynthMode, hn)}');
  stdout.writeln('major-third root errors: chart minor read as its relative major $relMajor, '
      'chart major read as its relative minor $relMinor');
  stdout.writeln('at those instants the chart chord third is in the chroma: present $thirdPresent, '
      'absent $thirdAbsent');
  stdout.writeln('rows: /tmp/key_ceiling_rows.csv');
}

class _C {
  _C(this.value, this.time, this.dur);
  final String value;
  final double time;
  final double dur;
}
