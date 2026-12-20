// Measure the app against GuitarSet: real acoustic guitar, with the lead sheets the players were
// given and time-aligned chord, beat and tempo labels.
//
//   dart run tools/guitarset.dart <audio_dir> <ann_dir> [holdout_prefix]
//
// Corpus, stated so every figure can carry it: GuitarSet (Zenodo 3371780, CC BY 4.0), the MIC
// recordings of the ACCOMPANIMENT takes (audio_mono-mic/*_comp_mic.wav), scored against the
// INSTRUCTED chord annotations (the chord sheet the player was handed), with the annotated tempo,
// beats and key from the same JAMS file. The performed chord labels are inferred from the notes and
// are not used for scoring; the two are compared to each other and reported as their own number.
//
// This measures guitar accompaniment alone: one acoustic guitar, played from a chord sheet, no
// vocal and no mix. It says nothing about a song with a singer over it.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

/// GuitarSet writes chords as `root:quality[/bass]`, e.g. `D#:maj`, `G#:min7`, `C:maj/3`, `N`.
/// This maps them onto the names the app prints, so an exact match means the same chord, not the
/// same string.
String appName(String gs) {
  if (gs == 'N' || gs.isEmpty) return 'N';
  final head = gs.split('/').first;
  final parts = head.split(':');
  final root = parts[0].replaceAll('b', 'b');
  final quality = parts.length > 1 ? parts[1] : 'maj';
  const map = {
    'maj': '',
    'min': 'm',
    'dim': 'dim',
    'aug': 'aug',
    '7': '7',
    'maj7': 'maj7',
    'min7': 'm7',
    'min6': 'm6',
    '6': '6',
    'sus2': 'sus2',
    'sus4': 'sus4',
    '9': '9',
    'maj9': 'maj9',
    'min9': 'm9',
    'dim7': 'dim7',
    'hdim7': 'm7b5',
  };
  final q = map[quality] ?? quality;
  return '$root$q';
}

class _Ann {
  _Ann(this.time, this.duration, this.value);
  final double time;
  final double duration;
  final String value;
  double get end => time + duration;
}

class _Jams {
  late List<_Ann> instructed;
  late List<_Ann> performed;
  late List<double> beats;
  late double tempo;
  late String key;
}

_Jams? readJams(String path) {
  final raw = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  final anns = (raw['annotations'] as List).cast<Map<String, dynamic>>();
  final j = _Jams();
  final chordAnns = anns.where((a) => a['namespace'] == 'chord').toList();
  if (chordAnns.length < 2) return null;
  // the instructed sheet has no transcription rules; the performed one says it was inferred
  Map<String, dynamic> performed = chordAnns.first;
  Map<String, dynamic> instructed = chordAnns.last;
  for (final a in chordAnns) {
    final rules = (a['annotation_metadata'] as Map?)?['annotation_rules'] as String? ?? '';
    if (rules.toLowerCase().contains('transcription')) {
      performed = a;
    } else {
      instructed = a;
    }
  }
  List<_Ann> parse(Map<String, dynamic> a) => [
        for (final e in (a['data'] as List).cast<Map<String, dynamic>>())
          _Ann((e['time'] as num).toDouble(), (e['duration'] as num).toDouble(),
              e['value'].toString()),
      ];
  j.instructed = parse(instructed);
  j.performed = parse(performed);
  final tempoAnn = anns.firstWhere((a) => a['namespace'] == 'tempo', orElse: () => {});
  j.tempo = tempoAnn.isEmpty ? 0 : ((tempoAnn['data'] as List).first['value'] as num).toDouble();
  final beatAnn = anns.firstWhere((a) => a['namespace'] == 'beat_position', orElse: () => {});
  j.beats = beatAnn.isEmpty
      ? const []
      : [for (final e in (beatAnn['data'] as List)) (e['time'] as num).toDouble()];
  final keyAnn = anns.firstWhere((a) => a['namespace'] == 'key_mode', orElse: () => {});
  j.key = keyAnn.isEmpty ? '' : (keyAnn['data'] as List).first['value'].toString();
  return j;
}

void main(List<String> args) {
  final audioDir = Directory(args.isNotEmpty ? args[0] : '/tmp/gs/audio');
  final annDir = Directory(args.length > 1 ? args[1] : '/tmp/gs/ann');
  final holdout = args.length > 2 ? args[2] : '05';
  final limit = Platform.environment['LIMIT'] == null ? 0 : int.parse(Platform.environment['LIMIT']!);
  if (Platform.environment['TEMPOSLOW'] == '0') Analyzer.tempoSlowCandidate = false;
  final bb = double.tryParse(Platform.environment['BASSBONUS'] ?? '');
  final bp = double.tryParse(Platform.environment['BASSPENALTY'] ?? '');
  if (bb != null) Analyzer.bassBonus = bb;
  if (bp != null) Analyzer.bassPenalty = bp;
  final sd = double.tryParse(Platform.environment['SEVENTHDROP'] ?? '');
  if (sd != null) Analyzer.seventhDropRatio = sd;
  final qp = double.tryParse(Platform.environment['QUALITYPRIOR'] ?? '');
  if (qp != null) Analyzer.seventhWeight = qp;
  final kc = Platform.environment['KEYCONSTRAINT'] == '1';
  if (bb != null || bp != null || qp != null || kc) {
    stdout.writeln('tuning: bassBonus $bb bassPenalty $bp seventhWeight $qp keyConstraint $kc');
  }

  final files = audioDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('_comp_mic.wav'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  if (limit > 0) files.length = math.min(limit, files.length);

  var n = 0;
  var chordSegs = 0, rootHits = 0, exactHits = 0, outOfVocab = 0, noChord = 0;
  var wrongRoot = 0, rootOnly = 0;
  final confusion = <String, int>{};
  var tempoRight = 0, tempoDouble = 0, tempoHalf = 0, tempoOther = 0;
  var beatPrecisionHits = 0, beatPrecisionTotal = 0, beatRecallHits = 0, beatRecallTotal = 0;
  var keyRootHits = 0, keyModeHits = 0;
  var disRoot = 0, disQuality = 0, disTotal = 0;
  var ms = 0;

  // the held-out set is reported on its own and never mixed into the headline
  var hN = 0, hChord = 0, hRoot = 0, hExact = 0, hTempoRight = 0, hTempoDouble = 0, hTempoHalf = 0;
  var hKeyRoot = 0, hKeyMode = 0;
  var hBeatHits = 0, hBeatTotal = 0, hBeatRecallHits = 0, hBeatRecallTotal = 0;

  final rows = <String>[];
  for (final f in files) {
    final base = f.uri.pathSegments.last.replaceAll('_mic.wav', '');
    final jamsFile = File('${annDir.path}/${base}.jams');
    if (!jamsFile.existsSync()) continue;
    final j = readJams(jamsFile.path);
    if (j == null) continue;
    final pcm = decodeWav(f.readAsBytesSync());
    if (pcm == null) continue;
    final sw = Stopwatch()..start();
    var r = Analyzer().analyse(pcm);
    if (kc) {
      // the key the app itself read, then the chord stage held to that key's chords
      final parts = r.keyName.split(' ');
      Analyzer.keyConstraintRoot = pcOf(parts.first);
      Analyzer.keyConstraintMode = parts.length > 1 ? parts[1] : 'major';
      r = Analyzer().analyse(pcm);
    }
    sw.stop();
    ms += sw.elapsedMilliseconds;
    n++;

    // ---- tempo
    final ratio = j.tempo == 0 ? 0.0 : r.bpm / j.tempo;
    final right = (ratio - 1).abs() < 0.04;
    final dbl = (ratio - 2).abs() < 0.08;
    final half = (ratio - 0.5).abs() < 0.04;
    if (right) {
      tempoRight++;
    } else if (dbl) {
      tempoDouble++;
    } else if (half) {
      tempoHalf++;
    } else {
      tempoOther++;
    }

    // ---- beats: a match is within 70 ms, the usual tolerance
    var pHits = 0, rHits = 0;
    for (final b in r.beats) {
      for (final t in j.beats) {
        if ((b - t).abs() <= 0.07) {
          pHits++;
          break;
        }
      }
    }
    for (final t in j.beats) {
      for (final b in r.beats) {
        if ((b - t).abs() <= 0.07) {
          rHits++;
          break;
        }
      }
    }
    beatPrecisionHits += pHits;
    beatPrecisionTotal += r.beats.length;
    beatRecallHits += rHits;
    beatRecallTotal += j.beats.length;

    // ---- key
    final appKey = r.keyName; // e.g. "Eb major"
    final wantKey = j.key.replaceAll(':', ' '); // "Eb major"
    final appRoot = pcOf(rootOf(appKey));
    final wantRoot = pcOf(rootOf(wantKey));
    if (appRoot == wantRoot) keyRootHits++;
    if (appKey.trim() == wantKey.trim()) keyModeHits++;

    // ---- chords, against the instructed sheet, segment by segment
    var fileSegs = 0, fileRoot = 0, fileExact = 0;
    for (final seg in j.instructed) {
      if (seg.value == 'N') {
        noChord++;
        continue;
      }
      final mid = seg.time + seg.duration / 2;
      String? got;
      for (final bar in r.bars) {
        for (final s in bar.segments) {
          if (mid >= s.start && mid < s.end) {
            got = s.chord;
            break;
          }
        }
        if (got != null) break;
      }
      if (got == null) continue;
      final want = appName(seg.value);
      if (!['', 'm', 'dim', 'aug', '7', 'maj7', 'm7'].contains(want.replaceFirst(RegExp(r'^[A-G][#b]?'), ''))) {
        outOfVocab++;
      }
      fileSegs++;
      final rootOk = pcOf(rootOf(got)) == pcOf(rootOf(want));
      if (rootOk) fileRoot++;
      if (got == want) {
        fileExact++;
      } else if (rootOk) {
        rootOnly++;
        final wq = want.replaceFirst(RegExp(r'^[A-G][#b]?'), '');
        final gq = got.replaceFirst(RegExp(r'^[A-G][#b]?'), '');
        final k = 'want "$wq" got "$gq"';
        confusion[k] = (confusion[k] ?? 0) + 1;
      } else {
        wrongRoot++;
      }

      // the two annotations against each other, on the same instant
      _Ann? perf;
      for (final p in j.performed) {
        if (mid >= p.time && mid < p.end) {
          perf = p;
          break;
        }
      }
      if (perf != null && perf.value != 'N') {
        disTotal++;
        final pName = appName(perf.value);
        if (pcOf(rootOf(pName)) != pcOf(rootOf(want))) disRoot++;
        if (pName != want) disQuality++;
      }
    }
    chordSegs += fileSegs;
    rootHits += fileRoot;
    exactHits += fileExact;

    final isHoldout = base.startsWith(holdout);
    if (isHoldout) {
      hN++;
      hChord += fileSegs;
      hRoot += fileRoot;
      hExact += fileExact;
      if (right) hTempoRight++;
      if (dbl) hTempoDouble++;
      if (half) hTempoHalf++;
      hBeatHits += pHits;
      hBeatTotal += r.beats.length;
      if (appRoot == wantRoot) hKeyRoot++;
      if (appKey.trim() == wantKey.trim()) hKeyMode++;
      hBeatRecallHits += rHits;
      hBeatRecallTotal += j.beats.length;
    }

    rows.add([
      base,
      j.tempo.toStringAsFixed(1),
      r.bpm.toStringAsFixed(1),
      ratio.toStringAsFixed(2),
      wantKey,
      appKey,
      fileSegs.toString(),
      fileSegs == 0 ? '-' : (100 * fileRoot / fileSegs).toStringAsFixed(1),
      fileSegs == 0 ? '-' : (100 * fileExact / fileSegs).toStringAsFixed(1),
      isHoldout ? 'holdout' : 'dev',
    ].join(','));
  }

  File('/tmp/guitarset_rows.csv').writeAsStringSync(
      'file,ann_tempo,app_tempo,ratio,ann_key,app_key,segs,root,exact,set\n${rows.join('\n')}\n');

  String pct(int a, int b) => b == 0 ? '-' : '${(100 * a / b).toStringAsFixed(1)}%';
  stdout.writeln('GuitarSet (Zenodo 3371780, CC BY 4.0), audio_mono-mic, accompaniment takes,');
  stdout.writeln('scored against the instructed chord annotations. $n files, ${ms ~/ n} ms per file.');
  stdout.writeln('');
  stdout.writeln('tempo   right ${pct(tempoRight, n)} ($tempoRight/$n), doubled '
      '${pct(tempoDouble, n)}, halved ${pct(tempoHalf, n)}, other ${pct(tempoOther, n)}');
  final p = beatPrecisionTotal == 0 ? 0.0 : beatPrecisionHits / beatPrecisionTotal;
  final rc = beatRecallTotal == 0 ? 0.0 : beatRecallHits / beatRecallTotal;
  final f1 = (p + rc) == 0 ? 0.0 : 2 * p * rc / (p + rc);
  stdout.writeln('beat    precision ${(100 * p).toStringAsFixed(1)}%, recall '
      '${(100 * rc).toStringAsFixed(1)}%, F ${(100 * f1).toStringAsFixed(1)}% (70 ms window)');
  stdout.writeln('chord   root ${pct(rootHits, chordSegs)} ($rootHits/$chordSegs segments), exact '
      '${pct(exactHits, chordSegs)}; $outOfVocab segments name a chord the app has no template for; '
      '$noChord no-chord segments skipped');
  stdout.writeln('buckets wrong root ${pct(wrongRoot, chordSegs)} ($wrongRoot), right root wrong '
      'quality ${pct(rootOnly, chordSegs)} ($rootOnly), right root right quality '
      '${pct(exactHits, chordSegs)} ($exactHits)');
  final top = confusion.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  stdout.writeln('quality misses: ${top.take(8).map((e) => '${e.key} x${e.value}').join('; ')}');
  stdout.writeln('key     root ${pct(keyRootHits, n)}, root and mode ${pct(keyModeHits, n)}');
  stdout.writeln('labels  instructed against performed, on ${disTotal} instants: root disagrees '
      '${pct(disRoot, disTotal)}, quality disagrees ${pct(disQuality, disTotal)}');
  stdout.writeln('');
  stdout.writeln('held out (files starting "$holdout"): $hN files, never used for tuning');
  stdout.writeln('  tempo right ${pct(hTempoRight, hN)}, doubled ${pct(hTempoDouble, hN)}, halved '
      '${pct(hTempoHalf, hN)}');
  stdout.writeln('  beat    precision ${pct(hBeatHits, hBeatTotal)}, recall '
      '${pct(hBeatRecallHits, hBeatRecallTotal)}');
  stdout.writeln('  chord   root ${pct(hRoot, hChord)} ($hRoot/$hChord), exact ${pct(hExact, hChord)}');
  stdout.writeln('  key     root ${pct(hKeyRoot, hN)}, root and mode ${pct(hKeyMode, hN)}');
  stdout.writeln('');
  stdout.writeln('per-file rows: /tmp/guitarset_rows.csv');
}
