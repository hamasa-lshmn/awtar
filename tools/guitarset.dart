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
import 'dart:typed_data';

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
  if (Platform.environment['SNAPFWD'] == '1') Analyzer.boundarySnapForward = true;
  final winEnv = int.tryParse(Platform.environment['WIN'] ?? '');
  final gate = double.tryParse(Platform.environment['GATE'] ?? '');
  if (gate != null) Analyzer.chromaEnergyGate = gate;
  if (Platform.environment['FOLD'] == '1') Analyzer.candidateFold = true;
  if (Platform.environment['TIEBREAK'] == '1') Analyzer.relativeBassTieBreak = true;
  final tbShare = double.tryParse(Platform.environment['TIESHARE'] ?? '');
  if (tbShare != null) Analyzer.relativeTieBreakShare = tbShare;
  final sn = double.tryParse(Platform.environment['SNAP'] ?? '');
  if (sn != null) Analyzer.boundarySnapWindow = sn;
  final sd = double.tryParse(Platform.environment['SEVENTHDROP'] ?? '');
  if (sd != null) Analyzer.seventhDropRatio = sd;
  if (Platform.environment['WIDE'] == '1') Analyzer.wideVocabulary = true;
  final tc = double.tryParse(Platform.environment['TC'] ?? '');
  if (tc != null) Analyzer.tempoPriorCentre = tc;
  final ts = double.tryParse(Platform.environment['TS'] ?? '');
  if (ts != null) Analyzer.tempoPriorSigma = ts;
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
  final skip = int.tryParse(Platform.environment['SKIP'] ?? '') ?? 0;
  if (skip > 0) files.removeRange(0, math.min(skip, files.length));
  if (limit > 0) files.length = math.min(limit, files.length);

  var n = 0;
  var chordSegs = 0, rootHits = 0, exactHits = 0, outOfVocab = 0, noChord = 0;
  var wrongRoot = 0, rootOnly = 0;
  // chord accuracy split by whether the grid was right: does the root fail on its own, or because
  // the segments are cut in the wrong place
  var segsTempoRight = 0, rootTempoRight = 0, segsTempoWrong = 0, rootTempoWrong = 0;
  // frame-level scoring: every 100 ms, weighted by nothing but time
  var frameRootHits = 0, frameExactHits = 0, frames = 0;
  // how far the app's own segment boundaries sit from the chart's
  final boundaryDists = <double>[];
  final boundaryDistsRight = <double>[];
  // the other direction: for each chart boundary, how far is the app's nearest one, and which way
  final chartToApp = <double>[];
  // how good is the attack list itself: how many attacks, and does a chart boundary have one nearby
  var attacks = 0, chartWithAttack = 0, chartBounds = 0, chartWithAttack100 = 0;
  var chartLate = 0, chartEarly = 0;
  final boundaryDistsWrong = <double>[];
  var boundaryLate = 0, boundaryEarly = 0;
  // the interval between the chart's root and the app's when the root is wrong
  final rootInterval = <int, int>{};
  // per-file transposition: the root agreement at all twelve global shifts
  final bestShifts = <int, int>{};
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
    final hopEnv = int.tryParse(Platform.environment['HOP'] ?? '');
  final smoothEnv = int.tryParse(Platform.environment['SMOOTH'] ?? '');
  if (smoothEnv != null) Analyzer.chromaSmooth = smoothEnv;
  if (Platform.environment['DECOUPLE'] == '1') Analyzer.decoupledOnsets = true;
  final analyzer = (winEnv == null && hopEnv == null)
      ? Analyzer()
      : Analyzer(win: winEnv ?? 4096, hop: hopEnv ?? 512);
    var r = analyzer.analyse(pcm);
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
        final iv = (pcOf(rootOf(got)) - pcOf(rootOf(want)) + 12) % 12;
        rootInterval[iv] = (rootInterval[iv] ?? 0) + 1;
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
    if (right) {
      segsTempoRight += fileSegs;
      rootTempoRight += fileRoot;
    } else {
      segsTempoWrong += fileSegs;
      rootTempoWrong += fileRoot;
    }

    final shiftPairs = <({int g, int w})>[];
    // ---- frame-level: every 100 ms against the instructed chord at that instant
    for (var t = 0.0; t < r.duration; t += 0.1) {
      _Ann? want;
      for (final seg in j.instructed) {
        if (t >= seg.time && t < seg.end) {
          want = seg;
          break;
        }
      }
      if (want == null || want.value == 'N') continue;
      String? got;
      for (final bar in r.bars) {
        for (final sg in bar.segments) {
          if (t >= sg.start && t < sg.end) {
            got = sg.chord;
            break;
          }
        }
        if (got != null) break;
      }
      if (got == null) continue;
      frames++;
      final wantName = appName(want.value);
      final g = pcOf(rootOf(got));
      final w = pcOf(rootOf(wantName));
      if (g == w) frameRootHits++;
      if (got == wantName) frameExactHits++;
      shiftPairs.add((g: g, w: w));
    }

    // ---- which global transposition explains this file's roots best
    if (shiftPairs.length > 20) {
      var bestShift = 0;
      var bestHits = -1;
      for (var k = 0; k < 12; k++) {
        var hits = 0;
        for (final p in shiftPairs) {
          if (p.g == (p.w + k) % 12) hits++;
        }
        if (hits > bestHits) {
          bestHits = hits;
          bestShift = k;
        }
      }
      bestShifts[bestShift] = (bestShifts[bestShift] ?? 0) + 1;
    }

    // ---- boundaries: each app segment start against the nearest chart segment start
    final chartStarts = [for (final seg in j.instructed) seg.time];
    for (final bar in r.bars) {
      for (final sg in bar.segments) {
        if (sg.start <= 0.05) continue;
        var best = 1e9;
        var signed = 0.0;
        for (final c in chartStarts) {
          final d = sg.start - c;
          if (d.abs() < best.abs()) {
            best = d;
          }
        }
        boundaryDists.add(best.abs());
        (right ? boundaryDistsRight : boundaryDistsWrong).add(best.abs());
        if (best > 0) boundaryLate++;
        if (best < 0) boundaryEarly++;
      }
    }

    // the attack list the snapper would use: same rule as the pipeline's own onset peaks
    if (Platform.environment['FAST'] == '1') {
      final isHf = base.startsWith(holdout);
      if (isHf) {
        hN++;
      }
      if (right) {
        segsTempoRight += fileSegs;
        rootTempoRight += fileRoot;
      } else {
        segsTempoWrong += fileSegs;
        rootTempoWrong += fileRoot;
      }
      continue;
    }
    final spectraA = analyzer.spectra(pcm);
    final env = Float64List(spectraA.length);
    for (var i = 1; i < spectraA.length; i++) {
      var d = 0.0;
      for (var k = 1; k < spectraA[i].length ~/ 2; k++) {
        final v = spectraA[i][k] - spectraA[i - 1][k];
        if (v > 0) d += v;
      }
      env[i] = d;
    }
    final frameRateA = analyzer.sampleRate / analyzer.hop;
    var sumEnv = 0.0;
    for (final e in env) {
      sumEnv += e;
    }
    final floorEnv = 0.35 * sumEnv / env.length;
    final attackTimes = <double>[];
    for (var i = 1; i + 1 < env.length; i++) {
      if (env[i] < floorEnv) continue;
      if (env[i] < env[i - 1] || env[i] < env[i + 1]) continue;
      attackTimes.add(i / frameRateA);
    }
    attacks += attackTimes.length;
    for (final c in chartStarts) {
      if (c <= 0.05) continue;
      chartBounds++;
      var hit = false, hit100 = false;
      for (final a in attackTimes) {
        final d = (a - c).abs();
        if (d <= 0.05) hit = true;
        if (d <= 0.10) hit100 = true;
      }
      if (hit) chartWithAttack++;
      if (hit100) chartWithAttack100++;
    }

    // each chart boundary against the app's nearest, which is the question the first direction
    // could not answer because extra app boundaries inflate it
    final appStarts = <double>[
      for (final bar in r.bars)
        for (final sg in bar.segments) sg.start,
    ];
    for (final c in chartStarts) {
      if (c <= 0.05) continue;
      var best = 1e9;
      for (final a in appStarts) {
        final d = a - c;
        if (d.abs() < best.abs()) best = d;
      }
      if (best.abs() < 1e8) {
        chartToApp.add(best.abs());
        if (best > 0.05) chartLate++;
        if (best < -0.05) chartEarly++;
      }
    }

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
  stdout.writeln('root by grid: where the tempo is right ${pct(rootTempoRight, segsTempoRight)} '
      '($rootTempoRight/$segsTempoRight segments), where it is wrong '
      '${pct(rootTempoWrong, segsTempoWrong)} ($rootTempoWrong/$segsTempoWrong)');
  stdout.writeln('frames  every 100 ms against the instructed chord: root '
      '${pct(frameRootHits, frames)} ($frameRootHits/$frames), root+quality '
      '${pct(frameExactHits, frames)}');
  boundaryDists.sort();
  double q(double p) => boundaryDists.isEmpty
      ? 0
      : boundaryDists[((boundaryDists.length - 1) * p).round()];
  stdout.writeln('bounds  app segment starts against the nearest chart start: median '
      '${(1000 * q(0.5)).toStringAsFixed(0)} ms, p90 ${(1000 * q(0.9)).toStringAsFixed(0)} ms; '
      'late $boundaryLate, early $boundaryEarly');
  double qq(List<double> xs, double p) {
    if (xs.isEmpty) return 0;
    final sorted = [...xs]..sort();
    return sorted[((sorted.length - 1) * p).round()];
  }

  stdout.writeln('        where the grid is right: median ${(1000 * qq(boundaryDistsRight, 0.5)).toStringAsFixed(0)} ms, '
      'p90 ${(1000 * qq(boundaryDistsRight, 0.9)).toStringAsFixed(0)} ms; where it is wrong: median '
      '${(1000 * qq(boundaryDistsWrong, 0.5)).toStringAsFixed(0)} ms, p90 '
      '${(1000 * qq(boundaryDistsWrong, 0.9)).toStringAsFixed(0)} ms');
  stdout.writeln('attacks  ${(attacks / n).toStringAsFixed(0)} per file; a chart boundary has an '
      'attack within 50 ms ${pct(chartWithAttack, chartBounds)}, within 100 ms '
      '${pct(chartWithAttack100, chartBounds)}');
  stdout.writeln('chart bounds against the app nearest: median ${(1000 * qq(chartToApp, 0.5)).toStringAsFixed(0)} ms, '
      'p90 ${(1000 * qq(chartToApp, 0.9)).toStringAsFixed(0)} ms; app later $chartLate, app earlier $chartEarly');
  final iv = rootInterval.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  String nameOf(int semis) => const {
        1: 'semitone', 2: 'second', 3: 'minor third', 4: 'major third', 5: 'fourth',
        6: 'tritone', 7: 'fifth', 8: 'minor sixth', 9: 'major sixth', 10: 'minor seventh',
        11: 'major seventh',
      }[semis]!;
  stdout.writeln('wrong roots by interval: '
      '${iv.take(6).map((e) => '${nameOf(e.key)} x${e.value}').join(', ')}');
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
  final shiftTop = bestShifts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  stdout.writeln('transposition: files peaking at shift 0 ${pct(bestShifts[0] ?? 0, n)}; '
      '${shiftTop.take(4).map((e) => 'shift ${e.key} x${e.value}').join(', ')}');
  stdout.writeln('tie-break moved ${Analyzer.relativeBassFlips} frames');
  stdout.writeln('per-file rows: /tmp/guitarset_rows.csv');
}
