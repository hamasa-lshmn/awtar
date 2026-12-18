import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:awtar/analysis/pipeline.dart';
import 'package:flutter_test/flutter_test.dart';

/// Measures the Dart pipeline against a corpus with known chords, using the same four metrics the
/// JavaScript reference used: root accuracy, major/minor accuracy, exact chord name, and bar
/// boundary accuracy (a detected bar counts as correct if its start is within half a beat of the
/// truth bar it belongs to).
///
/// The corpus in test/corpus/ is synthesised by tools/corpus.py, so its ground truth is exact. The
/// harness does not care where a file came from: drop real recordings into the same folder with a
/// matching entry in ground_truth.json and they are measured the same way.
class CaseScore {
  CaseScore(this.name, this.rootAcc, this.qualityAcc, this.exactAcc, this.boundaryAcc, this.detectedBars, this.truthBars, this.bpm, this.truthBpm);
  final String name;
  final double rootAcc;
  final double qualityAcc;
  final double exactAcc;
  final double boundaryAcc;
  final int detectedBars;
  final int truthBars;
  final double bpm;
  final double truthBpm;
}

void main() {
  final corpusDir = Directory('test/corpus');
  final truthFile = File('test/corpus/ground_truth.json');

  test('corpus is present', () {
    expect(truthFile.existsSync(), isTrue, reason: 'run tools/corpus.py');
    final truth = jsonDecode(truthFile.readAsStringSync()) as Map<String, dynamic>;
    expect((truth['cases'] as List).length, greaterThanOrEqualTo(6));
  });

  test('measures every corpus case and prints the table', () {
    final truth = jsonDecode(truthFile.readAsStringSync()) as Map<String, dynamic>;
    final cases = (truth['cases'] as List).cast<Map<String, dynamic>>();
    final scores = <CaseScore>[];

    for (final c in cases) {
      final file = File('${corpusDir.path}/${c['file']}');
      if (!file.existsSync()) continue;
      final pcm = decodeWav(file.readAsBytesSync());
      expect(pcm, isNotNull, reason: '${c['file']} must decode');

      final result = Analyzer().analyse(pcm!);
      final bars = (c['bars'] as List).cast<Map<String, dynamic>>();
      final beatLen = 60.0 / (c['bpm'] as num).toDouble();

      var rootHits = 0;
      var qualityHits = 0;
      var exactHits = 0;
      var boundaryHits = 0;
      var compared = 0;

      for (final tb in bars) {
        final tStart = (tb['start'] as num).toDouble();
        final tEnd = (tb['end'] as num).toDouble();
        final truthChord = tb['chord'] as String;
        // the detected bar that covers the middle of this truth bar
        final mid = (tStart + tEnd) / 2;
        final match = result.bars.where((b) => mid >= b.start && mid < b.end).toList();
        compared++;
        if (match.isEmpty) continue;
        final got = match.first;
        final gotRoot = _root(got.chord);
        final truthRoot = _root(truthChord);
        if (gotRoot == truthRoot) rootHits++;
        if (_isMinor(got.chord) == _isMinor(truthChord)) qualityHits++;
        if (got.chord == truthChord) exactHits++;
        if ((got.start - tStart).abs() <= beatLen / 2) boundaryHits++;
      }

      scores.add(CaseScore(
        c['file'] as String,
        compared == 0 ? 0 : rootHits / compared,
        compared == 0 ? 0 : qualityHits / compared,
        compared == 0 ? 0 : exactHits / compared,
        compared == 0 ? 0 : boundaryHits / compared,
        result.bars.length,
        bars.length,
        result.bpm,
        (c['bpm'] as num).toDouble(),
      ));
    }

    final buffer = StringBuffer();
    buffer.writeln('CASE                 ROOT   MAJ/MIN  EXACT  BOUNDARY  BARS(det/truth)  BPM(det/truth)');
    for (final s in scores) {
      buffer.writeln('${s.name.padRight(20)} '
          '${(s.rootAcc * 100).toStringAsFixed(0).padLeft(4)}%  '
          '${(s.qualityAcc * 100).toStringAsFixed(0).padLeft(6)}%  '
          '${(s.exactAcc * 100).toStringAsFixed(0).padLeft(4)}%  '
          '${(s.boundaryAcc * 100).toStringAsFixed(0).padLeft(6)}%  '
          '${'${s.detectedBars}/${s.truthBars}'.padLeft(13)}  '
          '${'${s.bpm.toStringAsFixed(0)}/${s.truthBpm.toStringAsFixed(0)}'.padLeft(12)}');
    }
    final n = scores.length;
    final meanRoot = scores.fold(0.0, (a, s) => a + s.rootAcc) / math.max(1, n);
    final meanQuality = scores.fold(0.0, (a, s) => a + s.qualityAcc) / math.max(1, n);
    final meanExact = scores.fold(0.0, (a, s) => a + s.exactAcc) / math.max(1, n);
    final meanBoundary = scores.fold(0.0, (a, s) => a + s.boundaryAcc) / math.max(1, n);
    buffer.writeln('${'MEAN'.padRight(20)} '
        '${(meanRoot * 100).toStringAsFixed(0).padLeft(4)}%  '
        '${(meanQuality * 100).toStringAsFixed(0).padLeft(6)}%  '
        '${(meanExact * 100).toStringAsFixed(0).padLeft(4)}%  '
        '${(meanBoundary * 100).toStringAsFixed(0).padLeft(6)}%');
    // ignore: avoid_print
    print(buffer.toString());

    // a floor, so a regression fails the build instead of quietly shipping
    expect(meanRoot, greaterThanOrEqualTo(0.90), reason: 'root accuracy floor (measured 96%)');
    expect(meanQuality, greaterThanOrEqualTo(0.85), reason: 'major/minor floor (measured 96%)');
    expect(meanExact, greaterThanOrEqualTo(0.85), reason: 'exact chord floor (measured 96%)');
    expect(meanBoundary, greaterThanOrEqualTo(0.9), reason: 'bar boundaries must stay aligned');
  });
}

String _root(String chord) {
  final m = RegExp(r'^([A-G][#b]?)').firstMatch(chord);
  return m?.group(1) ?? chord;
}

bool _isMinor(String chord) {
  final q = chord.replaceFirst(RegExp(r'^[A-G][#b]?'), '');
  return q.startsWith('m') && !q.startsWith('maj');
}
