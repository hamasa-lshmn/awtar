// Measure the chord stage on one real recording against a published chart.
//
//   dart run tools/real_song.dart <file.wav> <chart.txt>
//
// The chart file is two lines:
//   key: C major
//   tempo: 187        (the score's tempo, for reading the grid beside the app's; never used)
//   bars: C | Am | F | G7 | ...
// A bar written as `-` is a bar the chart leaves without a chord; it is skipped, not counted.
// one chord per bar, in playing order, exactly as the printed chart gives them.
//
// The app is asked for one chord per bar from its own downbeat grid. Bar k of the app is compared
// to bar k of the chart, searching a shift of 0-3 bars because a chart may start on a pickup; the
// shift used is printed. Root match is pitch class, exact match adds the quality. A song whose
// detected key does not match the chart's key is reported as rejected and not scored, because a
// wrong key makes every bar a different chord than the chart means.
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';

String rootOf(String chord) => RegExp(r'^[A-G][#b]?').firstMatch(chord)?.group(0) ?? chord;

int pcOf(String name) {
  const sharp = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  const flat = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
  var i = sharp.indexOf(name);
  if (i >= 0) return i;
  i = flat.indexOf(name);
  return i >= 0 ? i : 0;
}

/// "C major" -> (0, 'major'); "A minor" -> (9, 'minor'); a bare "C" is major.
(int, String) parseKey(String label) {
  final m = RegExp(r'^\s*([A-G][#b]?)\s*(.*)$').firstMatch(label);
  if (m == null) return (0, 'major');
  final root = pcOf(m.group(1)!);
  final rest = m.group(2)!.trim().toLowerCase();
  final mode = rest.isEmpty
      ? 'major'
      : rest.startsWith('min')
          ? 'minor'
          : rest.startsWith('maj')
              ? 'major'
              : rest;
  return (root, mode);
}

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('usage: dart run tools/real_song.dart <file.wav> <chart.txt>');
    exit(64);
  }
  final wav = File(args[0]);
  final chartFile = File(args[1]);
  String keyLabel = '';
  double? scoreBpm;
  final chart = <String>[];
  for (final line in chartFile.readAsLinesSync()) {
    final l = line.trim();
    if (l.isEmpty || l.startsWith('#')) continue;
    if (l.toLowerCase().startsWith('key:')) {
      keyLabel = l.substring(4).trim();
    } else if (l.toLowerCase().startsWith('tempo:')) {
      scoreBpm = double.tryParse(l.substring(6).trim());
    } else if (l.toLowerCase().startsWith('bars:')) {
      chart.addAll(_split(l.substring(5)));
    } else {
      chart.addAll(_split(l));
    }
  }
  if (chart.isEmpty) {
    stderr.writeln('no chords in ${chartFile.path}');
    exit(65);
  }

  final pcm = decodeWav(wav.readAsBytesSync());
  if (pcm == null) {
    stderr.writeln('cannot decode ${wav.path} as wav');
    exit(66);
  }
  final sw = Stopwatch()..start();
  var result = Analyzer().analyse(pcm);
  if (Platform.environment['KEYCONSTRAINT'] == '1') {
    // the key the app itself read, then the chord stage held to that key's own chords
    final (r, m) = parseKey(result.keyName);
    Analyzer.keyConstraintRoot = r;
    Analyzer.keyConstraintMode = m;
    result = Analyzer().analyse(pcm);
    stdout.writeln('constraint  chords limited to the ${result.keyName} chords');
  }
  sw.stop();

  final appBars = [for (final b in result.bars) b.chord];
  final (chartRoot, chartMode) = parseKey(keyLabel);
  final (detRoot, detMode) = parseKey(result.keyName);
  final keyOk = chartRoot == detRoot && chartMode == detMode;
  // the same key signature read as its relative: every chord in the chart's key is in this set too,
  // so the chords are comparable even though the app named the mode differently
  final relativeOk = !keyOk && ((chartRoot + 3) % 12 == detRoot || (detRoot + 3) % 12 == chartRoot)
      && (chartMode == 'major' || chartMode == 'minor')
      && (detMode == 'major' || detMode == 'minor');

  stdout.writeln('file      ${wav.uri.pathSegments.last}');
  stdout.writeln('chart     ${chartFile.uri.pathSegments.last}, ${chart.length} bars, key $keyLabel');
  stdout.writeln('app       ${result.bpm.toStringAsFixed(1)} bpm, ${appBars.length} bars, '
      'key ${result.keyName}, analysed in ${sw.elapsedMilliseconds} ms');
  if (scoreBpm != null) {
    stdout.writeln('grid      app ${result.bpm.toStringAsFixed(1)} bpm against score '
        '${scoreBpm.toStringAsFixed(1)} (x${(result.bpm / scoreBpm).toStringAsFixed(2)}), '
        'app ${appBars.length} bars against chart ${chart.length}');
  }
  if (!keyOk) {
    stdout.writeln('REJECTED  chart key ${keyLabel.isEmpty ? "(none given)" : keyLabel} '
        'is not the app key ${result.keyName}: not scored'
        '${relativeOk ? " (same key signature read as the relative)" : ""}');
    if (!relativeOk) return;
    stdout.writeln('          scored anyway, because the relative reading names the same seven '
        'notes: the number below is about the chords, not about the mode name');
  }

  var bestRoots = -1;
  var bestLine = '';
  for (var shift = 0; shift <= 3; shift++) {
    var rootHits = 0, exactHits = 0, compared = 0;
    for (var k = 0; k + shift < appBars.length && k < chart.length; k++) {
      final got = appBars[k + shift];
      final want = chart[k];
      // a bar the chart leaves empty (intro, rest, a spoken line) is not a chord to be right about
      if (want == '-') continue;
      compared++;
      if (pcOf(rootOf(got)) == pcOf(rootOf(want))) rootHits++;
      if (got == want) exactHits++;
    }
    if (compared == 0) continue;
    final line = 'shift $shift: root ${(100 * rootHits / compared).toStringAsFixed(1)}% '
        '($rootHits/$compared), exact ${(100 * exactHits / compared).toStringAsFixed(1)}%';
    stdout.writeln('  $line');
    if (rootHits > bestRoots) {
      bestRoots = rootHits;
      bestLine = line;
    }
  }
  stdout.writeln('RESULT    ${wav.uri.pathSegments.last}: $bestLine '
      '[chart ${chartFile.uri.pathSegments.last}]');
}

List<String> _split(String s) => s
    .split(RegExp(r'[|,\s]+'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toList();
