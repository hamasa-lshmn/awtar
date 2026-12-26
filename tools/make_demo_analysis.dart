// Regenerate the demo assets from the demo audio with the pipeline that is in the app.
//
// The first screen a player sees is the bundled demo. If the committed analysis was produced by an
// older pipeline, the sheet shows a chart the app could no longer reproduce, and the key on screen
// can disagree with the key the app's own analyser hears. This tool builds both assets from
// assets/demo/demo.m4a with the real pipeline, and `--check` compares what it builds against what is
// committed so CI can fail on drift instead of shipping it.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:awtar/analysis/pipeline.dart';

const _audio = 'flutter_app/assets/demo/demo.m4a';
const _analysis = 'flutter_app/assets/demo/analysis.json';
const _envelope = 'flutter_app/assets/demo/envelope.json';

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  final pcm = await _decode(_audio);
  final result = Analyzer().analyse(pcm);

  final analysisJson = _songJson(result,
      id: 'demo-band-clip',
      // a language-neutral title: the demo is the app's own clip, and a title in one script would
      // print in the other language's build
      title: 'Awtar demo',
      keyConfidence: 'medium',
      note: 'التحليل جاي من نفس الپايبلاين اللي في التطبيق، على نفس الكليب.');
  final envelopeJson = _envelopeJson(result);

  stdout.writeln('pipeline on $_audio: ${result.bars.length} bars, '
      '${result.bpm.toStringAsFixed(1)} bpm, ${result.keyName}, '
      '${result.bars.map((b) => b.chord).take(8).join(' ')}');

  if (check) {
    var failures = 0;
    failures += _compare(_analysis, analysisJson);
    failures += _compare(_envelope, envelopeJson);
    if (failures > 0) {
      stdout.writeln('the committed demo assets are not what this pipeline produces: '
          'run tools/make_demo_analysis.dart --write and commit the result');
      exit(1);
    }
    stdout.writeln('demo assets match the pipeline');
    return;
  }

  File(_analysis).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(analysisJson));
  File(_envelope).writeAsStringSync(jsonEncode(envelopeJson));
  stdout.writeln('wrote $_analysis and $_envelope');
}

int _compare(String path, Map<String, dynamic> fresh) {
  final file = File(path);
  if (!file.existsSync()) {
    stdout.writeln('MISSING $path');
    return 1;
  }
  final committed = jsonDecode(file.readAsStringSync());
  final differences = <String>[];
  _diff('', committed, fresh, differences);
  if (differences.isEmpty) return 0;
  stdout.writeln('DRIFT $path');
  for (final d in differences.take(8)) {
    stdout.writeln('  $d');
  }
  if (committed is Map && fresh['bars'] is List) {
    final oldBars = (committed['bars'] as List).map((b) => b['chord']).join(' ');
    final newBars = (fresh['bars'] as List).map((b) => b['chord']).join(' ');
    stdout.writeln('  bars committed: $oldBars');
    stdout.writeln('  bars now:       $newBars');
  }
  return 1;
}

/// A real pipeline change moves chords, bar counts, times or the key. A last-digit difference in a
/// float is the CPU, not a change, so numbers are compared with a tolerance: the gate is there to
/// catch a demo asset that no longer matches the analyser, not to fail the build on rounding.
void _diff(String where, Object? a, Object? b, List<String> out) {
  if (out.length >= 8) return;
  if (a is num && b is num) {
    final tolerance = where.contains('bpm') ? 0.2 : 0.005;
    if ((a - b).abs() > tolerance) out.add('$where: $a → $b');
    return;
  }
  if (a is List && b is List) {
    if (a.length != b.length) {
      out.add('$where: length ${a.length} → ${b.length}');
      return;
    }
    for (var i = 0; i < a.length; i++) {
      _diff('$where[$i]', a[i], b[i], out);
    }
    return;
  }
  if (a is Map && b is Map) {
    final keys = {...a.keys, ...b.keys};
    for (final key in keys) {
      _diff(where.isEmpty ? '$key' : '$where.$key', a[key], b[key], out);
    }
    return;
  }
  if ('$a' != '$b') out.add('$where: $a → $b');
}

Map<String, dynamic> _songJson(AnalysisResult r,
    {required String id,
    required String title,
    required String keyConfidence,
    required String note}) {
  double d3(double v) => double.parse(v.toStringAsFixed(3));
  return {
    'id': id,
    'title': title,
    'duration': d3(r.duration),
    'bpm': double.parse(r.bpm.toStringAsFixed(1)),
    'tempoStable': true,
    'tempoConfidence': r.gridConfidence,
    'beats': r.beats.map(d3).toList(),
    'downbeatPhase': 0,
    'bars': [
      for (final bar in r.bars)
        {
          'index': bar.index,
          'start': d3(bar.start),
          'end': d3(bar.end),
          'chord': bar.chord,
          'confidence': double.parse(bar.confidence.toStringAsFixed(2)),
          'chords': [
            for (final part in bar.segments)
              {
                'start': d3(part.start),
                'end': d3(part.end),
                'chord': part.chord,
                'confidence': double.parse(part.confidence.toStringAsFixed(2)),
              },
          ],
        },
    ],
    'chords': [for (final bar in r.bars) bar.chord],
    'key': {
      'name': r.keyName,
      'confidence': keyConfidence,
      'scaleNotes': _scaleNotes(r.keyName),
    },
    'sections': [
      for (final s in r.sections)
        {'label': s.label, 'start': d3(s.start), 'end': d3(s.end)},
    ],
    'maqam': const <Map<String, dynamic>>[],
    'note': note,
  };
}

/// The same curves toEnvelope builds in the app, kept here so the tool has no Flutter import.
Map<String, dynamic> _envelopeJson(AnalysisResult r) {
  final centroid = <double>[];
  var prev = 0.0;
  for (final v in r.rms) {
    centroid.add(((v - prev).abs().clamp(0.0, 1.0)) * 4);
    prev = v;
  }
  final smooth = <double>[];
  var acc = 0.0;
  for (final v in r.rms) {
    acc = acc * 0.6 + v * 0.4;
    smooth.add(acc.clamp(0.0, 1.0));
  }
  double d4(double v) => double.parse(v.toStringAsFixed(4));
  return {
    'hopSeconds': r.hopSeconds,
    'rms': smooth.map(d4).toList(),
    'centroid': centroid.map(d4).toList(),
    'low': List<double>.filled(r.rms.length, 0.5).map(d4).toList(),
  };
}

List<String> _scaleNotes(String key) {
  const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  const major = [0, 2, 4, 5, 7, 9, 11];
  const minor = [0, 2, 3, 5, 7, 8, 10];
  final rootName = key.split(' ').first;
  final root = names.indexOf(rootName);
  if (root < 0) return const [];
  final steps = key.toLowerCase().contains('minor') ? minor : major;
  return [for (final s in steps) names[(root + s) % 12]];
}

Future<Float64List> _decode(String path) async {
  final out = File('/tmp/demo-analysis-pcm.f32');
  final ProcessResult ff;
  try {
    ff = await Process.run('ffmpeg', [
    '-v', 'error', '-y', '-i', path,
      '-ac', '1', '-ar', '22050', '-f', 'f32le', out.path,
    ]);
  } on ProcessException {
    stderr.writeln('ffmpeg is not installed: this harness decodes the demo audio with it. '
        'Install ffmpeg, or run the check where it exists.');
    exit(2);
  }
  if (ff.exitCode != 0) {
    stderr.writeln('decode failed: ${ff.stderr}');
    exit(2);
  }
  final bytes = await out.readAsBytes();
  final floats = Float32List.view(bytes.buffer, bytes.offsetInBytes, bytes.length ~/ 4);
  final pcm = Float64List(floats.length);
  for (var i = 0; i < floats.length; i++) {
    pcm[i] = floats[i];
  }
  out.deleteSync();
  return pcm;
}
