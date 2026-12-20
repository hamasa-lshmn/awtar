// What is actually in the chroma when a plain major or minor chord is sounding, in the chord's own
// frame of reference. A diagnostic: nothing here changes the app.
//
//   dart run tools/chroma_profile.dart <audio_dir> <ann_dir> [holdout]
//
// For every 100 ms where the instructed sheet says a plain major (or plain minor) chord, the audio
// chroma at that instant is rotated so bin 0 is the chord's root and added to a running average.
// The averages are then split by whether the app got the root right, and, when it did not, by which
// way it was wrong. Each row is normalised so the root is 1.00.
//
// Corpus: GuitarSet (CC BY 4.0), audio_mono-mic accompaniment takes, 180 files, player 05 held out.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../flutter_app/lib/analysis/pipeline.dart';

int pcOf(String name) {
  const sharp = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  const flat = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
  var i = sharp.indexOf(name);
  if (i >= 0) return i;
  i = flat.indexOf(name);
  return i >= 0 ? i : 0;
}

String rootOf(String chord) => RegExp(r'^[A-G][#b]?').firstMatch(chord)?.group(0) ?? chord;

String qualityOf(String gs) {
  final head = gs.split('/').first;
  final parts = head.split(':');
  return parts.length > 1 ? parts[1] : 'maj';
}

void main(List<String> args) {
  final audioDir = Directory(args.isNotEmpty ? args[0] : '/tmp/gs/audio');
  final annDir = Directory(args.length > 1 ? args[1] : '/tmp/gs/ann');

  final files = audioDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('_comp_mic.wav'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  const groupNames = [
    'major, root right',
    'major, read as relative minor',
    'major, wrong some other way',
    'minor, root right',
    'minor, read as relative major',
    'minor, wrong some other way',
  ];
  final sums = {for (final g in groupNames) g: Float64List(12)};
  final counts = {for (final g in groupNames) g: 0};

  for (final f in files) {
    final base = f.uri.pathSegments.last.replaceAll('_mic.wav', '');
    final jams = File('${annDir.path}/$base.jams');
    if (!jams.existsSync()) continue;
    final raw = jsonDecode(jams.readAsStringSync()) as Map<String, dynamic>;
    final anns = (raw['annotations'] as List).cast<Map<String, dynamic>>();
    final chordAnns = anns.where((a) => a['namespace'] == 'chord').toList();
    if (chordAnns.isEmpty) continue;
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

    final pcm = decodeWav(f.readAsBytesSync());
    if (pcm == null) continue;
    final analyzer = Analyzer();
    final spectra = analyzer.spectra(pcm);
    final frameRate = analyzer.sampleRate / analyzer.hop;

    // the chroma of every frame, once
    final chroma = <Float64List>[];
    for (final frame in spectra) {
      final c = Float64List(12);
      for (var k = 1; k < frame.length ~/ 2; k++) {
        final freq = k * analyzer.sampleRate / analyzer.win;
        if (freq < 65 || freq > 2000) continue;
        final mag = frame[k];
        if (mag <= 0) continue;
        final midi = 69 + 12 * (math.log(freq / 440.0) / math.ln2);
        c[(midi.round() + 1200) % 12] += mag;
      }
      chroma.add(c);
    }

    final r = analyzer.analyse(pcm);
    for (final bar in r.bars) {
      for (final sg in bar.segments) {
        final mid = (sg.start + sg.end) / 2;
        String? want;
        double? wantTime, wantDur;
        for (final c in chart) {
          if (mid >= c.time && mid < c.time + c.dur) {
            want = c.value;
            wantTime = c.time;
            wantDur = c.dur;
            break;
          }
        }
        if (want == null || want == 'N') continue;
        final q = qualityOf(want);
        final plainMajor = q == 'maj';
        final plainMinor = q == 'min';
        if (!plainMajor && !plainMinor) continue;
        final wRoot = pcOf(want.split('/').first.split(':')[0]);
        final gRoot = pcOf(rootOf(sg.chord));
        final iv = (gRoot - wRoot + 12) % 12;
        String group;
        if (plainMajor) {
          group = iv == 0
              ? 'major, root right'
              : iv == 9
                  ? 'major, read as relative minor'
                  : 'major, wrong some other way';
        } else {
          group = iv == 0
              ? 'minor, root right'
              : iv == 3
                  ? 'minor, read as relative major'
                  : 'minor, wrong some other way';
        }
        final idx = (mid * frameRate).round().clamp(0, chroma.length - 1);
        final c = chroma[idx];
        for (var pc = 0; pc < 12; pc++) {
          sums[group]![(pc - wRoot + 12) % 12] += c[pc];
        }
        counts[group] = counts[group]! + 1;
      }
    }
  }

  stdout.writeln('GuitarSet accompaniment takes, 180 files, chroma in each chord\'s own frame, '
      'root = bin 0, each row normalised so the root is 1.00');
  stdout.writeln('group                            n     0     1     2     3     4     5     6     7     8     9    10    11');
  for (final g in groupNames) {
    final n = counts[g]!;
    if (n == 0) {
      stdout.writeln('${g.padRight(30)} ${n.toString().padLeft(5)}  (no frames)');
      continue;
    }
    final s = sums[g]!;
    final root = s[0] == 0 ? 1.0 : s[0];
    final cells = [for (var i = 0; i < 12; i++) (s[i] / root).toStringAsFixed(2).padLeft(5)];
    stdout.writeln('${g.padRight(30)} ${n.toString().padLeft(5)} ${cells.join(' ')}');
  }
}
