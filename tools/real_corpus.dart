// Measure the chord stage against rendered public-domain music with labels taken from the score.
//
//   dart run tools/real_corpus.dart [dir]
//
// The material is built by tools/render_corpus.py: OpenScore Lieder scores (CC0) rendered to audio,
// with one chord per bar labelled from the notes in that bar. Nothing here was tuned on; the corpus
// in test/corpus is where the pipeline was tuned, and this is where it has to hold up.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../flutter_app/lib/analysis/pipeline.dart';

String rootOf(String chord) => RegExp(r'^[A-G][#b]?').firstMatch(chord)?.group(0) ?? chord;
String qualityOf(String chord) => chord.substring(rootOf(chord).length);

/// C# and Db are the same key; compare pitch classes, not spellings.
int pcOf(String name) {
  const sharp = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  const flat = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
  var i = sharp.indexOf(name);
  if (i >= 0) return i;
  i = flat.indexOf(name);
  return i >= 0 ? i : 0;
}

void main(List<String> args) {
  final perBar = Platform.environment['PERBAR'] == '1';
  final ratio = double.tryParse(Platform.environment['RATIO'] ?? '');
  if (ratio != null) Analyzer.halfTempoRatio = ratio;
  final base = double.tryParse(Platform.environment['ROOTBASE'] ?? '');
  if (base != null) Analyzer.rootPresenceBase = base;
  final mn = double.tryParse(Platform.environment['MINBPM'] ?? '');
  if (mn != null) Analyzer.minBpm = mn;
  final mx = double.tryParse(Platform.environment['MAXBPM'] ?? '');
  if (mx != null) Analyzer.maxBpm = mx;
  if (Platform.environment['DURATION'] == '0') Analyzer.chordDurationPrior = false;
  final s1 = double.tryParse(Platform.environment['SW1'] ?? '');
  if (s1 != null) Analyzer.switchCostOne = s1;
  final s2 = double.tryParse(Platform.environment['SW2'] ?? '');
  if (s2 != null) Analyzer.switchCostTwo = s2;
  final s3 = double.tryParse(Platform.environment['SW3'] ?? '');
  if (s3 != null) Analyzer.switchCostThree = s3;
  final s4 = double.tryParse(Platform.environment['SW4'] ?? '');
  if (s4 != null) Analyzer.switchCostLong = s4;
  if (Platform.environment['WIDE'] == '1') Analyzer.wideVocabulary = true;
  final prior = double.tryParse(Platform.environment['PRIOR'] ?? '');
  if (prior != null) Analyzer.rareChordPrior = prior;
  if (Platform.environment['SLASH'] == '1') Analyzer.slashChords = true;
  if (Platform.environment['TEMPOSLOW'] == '1') Analyzer.tempoSlowCandidate = true;
  final dir = Directory(args.isNotEmpty ? args.first : '/tmp/rendered');
  final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  var sumRoot = 0.0, sumQuality = 0.0, sumExact = 0.0, sumBoundary = 0.0;
  var pieces = 0, bars = 0;
  // how the failures break down, so the report names them instead of averaging them away
  var tempoDouble = 0, tempoHalf = 0, tempoOk = 0, tempoOther = 0;
  var wrongAsInversion = 0, wrongRoot = 0;
  final worst = <MapEntry<String, double>>[];

  stdout.writeln('PIECE        KEY           BPM  BARS  ROOT  QUAL  EXACT  BOUNDARY  TIMBRE');
  for (final f in files) {
    if (f.path.endsWith('manifest.json')) continue;
    final meta = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    final id = meta['id'] as String;
    final wav = File('${dir.path}/$id.wav');
    if (!wav.existsSync()) continue;
    final pcm = decodeWav(wav.readAsBytesSync());
    if (pcm == null) continue;

    final sw = Stopwatch()..start();
    final result = Analyzer().analyse(pcm);
    sw.stop();

    final bpm = (meta['tempo'] as num).toDouble();
    final barQuarters = (meta['barQuarters'] as num).toDouble();
    final barSeconds = barQuarters * 60.0 / bpm;
    final truth = (meta['bars'] as List).cast<Map<String, dynamic>>();

    var rootHits = 0, qualityHits = 0, exactHits = 0, boundaryHits = 0, compared = 0;
    for (final t in truth) {
      final start = (t['start'] as num).toDouble() * 60.0 / bpm;
      final end = (t['end'] as num).toDouble() * 60.0 / bpm;
      final mid = (start + end) / 2;
      // every chord the sheet would show gets its own hit: a half-bar chord is an item of its own,
      // because that is what the sheet draws and what the player reads
      // PERBAR=1 measures the old way, one item per bar, so a change can be reported as a change
      // and not as a jump in the counting
      final match = perBar
          ? [
              for (final bar in result.bars)
                if (mid >= bar.start && mid < bar.end)
                  BarSegment(start: bar.start, end: bar.end, chord: bar.chord, confidence: bar.confidence),
            ]
          : [
              for (final bar in result.bars)
                for (final seg in bar.segments)
                  if (mid >= seg.start && mid < seg.end) seg,
            ];
      compared++;
      if (match.isEmpty) continue;
      final got = match.first;
      final want = t['chord'] as String;
      final gotRoot = pcOf(rootOf(got.chord));
      final wantRoot = pcOf(rootOf(want));
      if (gotRoot == wantRoot) {
        rootHits++;
      } else {
        wrongRoot++;
        // a third or a fifth of the real chord read as the root: an inversion the templates cannot
        // see, because they only know root position
        if ((gotRoot - wantRoot + 12) % 12 == 4 ||
            (gotRoot - wantRoot + 12) % 12 == 3 ||
            (gotRoot - wantRoot + 12) % 12 == 7) {
          wrongAsInversion++;
        }
      }
      if (qualityOf(got.chord) == qualityOf(want)) qualityHits++;
      if (got.chord == want) exactHits++;
      if ((got.start - start).abs() <= barSeconds / 8) boundaryHits++;
    }
    if (compared == 0) continue;
    final r = rootHits / compared;
    final q = qualityHits / compared;
    final e = exactHits / compared;
    final b = boundaryHits / compared;
    sumRoot += r;
    sumQuality += q;
    sumExact += e;
    sumBoundary += b;
    pieces++;
    bars += compared;
    worst.add(MapEntry(id, r));

    // tempo: the classic octave errors are what turn every bar into half a bar
    final ratio = result.bpm / bpm;
    if ((ratio - 1).abs() < 0.1) {
      tempoOk++;
    } else if ((ratio - 2).abs() < 0.2) {
      tempoDouble++;
    } else if ((ratio - 0.5).abs() < 0.1) {
      tempoHalf++;
    } else {
      tempoOther++;
    }

    final key = (meta['key'] as Map)['label'] as String;
    stdout.writeln('${id.padRight(12)} ${key.padRight(12)} '
        '${bpm.toStringAsFixed(0).padLeft(3)}  ${compared.toString().padLeft(4)}  '
        '${(100 * r).toStringAsFixed(0).padLeft(4)}% ${(100 * q).toStringAsFixed(0).padLeft(4)}% '
        '${(100 * e).toStringAsFixed(0).padLeft(5)}% ${(100 * b).toStringAsFixed(0).padLeft(8)}%  '
        '${meta['timbre']}  (${sw.elapsedMilliseconds} ms)');
  }

  worst.sort((a, b) => a.value.compareTo(b.value));
  stdout.writeln('\n$pieces pieces, $bars bars measured');
  stdout.writeln('root      ${(100 * sumRoot / math.max(1, pieces)).toStringAsFixed(1)}%');
  stdout.writeln('quality   ${(100 * sumQuality / math.max(1, pieces)).toStringAsFixed(1)}%');
  stdout.writeln('exact     ${(100 * sumExact / math.max(1, pieces)).toStringAsFixed(1)}%');
  stdout.writeln('boundary  ${(100 * sumBoundary / math.max(1, pieces)).toStringAsFixed(1)}%');
  stdout.writeln('worst five: ${worst.take(5).map((e) => '${e.key} ${(100 * e.value).toStringAsFixed(0)}%').join(', ')}');
  stdout.writeln('tempo: $tempoOk right, $tempoDouble doubled, $tempoHalf halved, $tempoOther other');
  stdout.writeln('wrong roots: $wrongRoot, of which $wrongAsInversion read the third or fifth as the root '
      '(${(100 * wrongAsInversion / math.max(1, wrongRoot)).toStringAsFixed(0)}% of the misses)');
}

/// Kept for the typed import: decodeWav returns Float64List.
typedef _Unused = Float64List;
