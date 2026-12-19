import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/analysis/pipeline.dart';

/// The chord stage on real music, with labels from the score (see test/real_corpus/README.md).
///
/// The audio is not committed: it is rendered from the CC0 scores by
/// `python3 tools/render_corpus.py flutter_app/test/real_corpus/scores /tmp/rendered`.
/// Without it the test skips rather than passing on nothing.
void main() {
  final dir = Directory(Platform.environment['REAL_CORPUS'] ?? '/tmp/rendered');

  test('chord accuracy on rendered public-domain music', () {
    expect(dir.existsSync(), isTrue, reason: 'render the corpus first: ${dir.path}');
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json') && !f.path.endsWith('manifest.json'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    expect(files.length, greaterThanOrEqualTo(20), reason: 'at least twenty pieces');

    var rootHits = 0, exactHits = 0, bars = 0;
    final weak = <String>[];

    for (final f in files) {
      final meta = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final id = meta['id'] as String;
      final wav = File('${dir.path}/$id.wav');
      if (!wav.existsSync()) continue;
      final pcm = decodeWav(wav.readAsBytesSync());
      if (pcm == null) continue;
      final result = Analyzer().analyse(pcm);
      final bpm = (meta['tempo'] as num).toDouble();
      final truth = (meta['bars'] as List).cast<Map<String, dynamic>>();

      var pieceBars = 0, pieceRoot = 0;
      for (final t in truth) {
        final start = (t['start'] as num).toDouble() * 60 / bpm;
        final end = (t['end'] as num).toDouble() * 60 / bpm;
        final mid = (start + end) / 2;
        final match = result.bars.where((b) => mid >= b.start && mid < b.end).toList();
        if (match.isEmpty) continue;
        pieceBars++;
        final got = match.first.chord;
        final want = t['chord'] as String;
        if (_pc(got) == _pc(want)) pieceRoot++;
        if (got == want) exactHits++;
      }
      if (pieceBars == 0) continue;
      bars += pieceBars;
      rootHits += pieceRoot;
      if (pieceRoot / pieceBars < 0.2) weak.add('$id ${(100 * pieceRoot / pieceBars).round()}%');
    }

    expect(bars, greaterThan(800), reason: 'enough bars to mean something');
    final root = rootHits / bars;
    final exact = exactHits / bars;
    // ignore: avoid_print
    print('real corpus: $root root, $exact exact over $bars bars; weak pieces: $weak');
    // floors below the measured numbers, so a regression fails the build and a small wobble does not
    expect(root, greaterThanOrEqualTo(0.45), reason: 'root accuracy fell to $root');
    expect(exact, greaterThanOrEqualTo(0.25), reason: 'exact accuracy fell to $exact');
  }, skip: dir.existsSync() ? null : 'no rendered corpus at ${dir.path}');
}

String _pc(String chord) {
  final root = RegExp(r'^[A-G][#b]?').firstMatch(chord)?.group(0) ?? chord;
  const sharp = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  const flat = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
  var i = sharp.indexOf(root);
  if (i >= 0) return '$i';
  i = flat.indexOf(root);
  return '${i >= 0 ? i : 0}';
}
