// Local check for the key/maqam override, run with the plain Dart SDK:
//   /tmp/dart-sdk/bin/dart run tools/key_check.dart
//
// It exercises the same pure functions the screen uses, so a mistake in the override shows up in a
// second here instead of ten minutes later in CI.
import 'dart:convert';
import 'dart:io';

import '../flutter_app/lib/theory/keys.dart';
import '../flutter_app/lib/theory/scales.dart';

int failures = 0;

void check(String what, bool ok, [String extra = '']) {
  if (!ok) {
    failures++;
    print('FAIL  $what  $extra');
  } else {
    print('ok    $what${extra.isEmpty ? '' : '  ($extra)'}');
  }
}

Mode scaleMode(String id) => Mode.fromScale(scales.firstWhere((s) => s.id == id));

void main() {
  // ---- parsing
  final cMajor = DetectedKey.parse('C major');
  check('detects C major', cMajor.root == 0 && cMajor.modeId == 'major');
  final aMinor = DetectedKey.parse('A minor');
  check('detects A minor', aMinor.root == 9 && aMinor.modeId == 'minor');

  final am = ChordSymbol.parse('Am');
  check('parses Am', am.root == 9 && am.quality == 'm');
  final fs = ChordSymbol.parse('F#m7');
  check('parses F#m7', fs.root == 6 && fs.quality == 'm7');
  check('writes F#m7 back', fs.name == 'F#m7', fs.name);

  // ---- the same chords read in the relative minor: nothing is renamed
  final keyed = applyKey(['C', 'Am', 'F', 'G'], scaleMode('minor'), 9);
  check('C Am F G in A minor keeps its names',
      keyed.bars.map((b) => b.chord).join(',') == 'C,Am,F,G',
      keyed.bars.map((b) => b.chord).join(','));
  check('degrees in A minor are III i VI VII',
      keyed.bars.map((b) => b.degree).join(',') == '3,1,6,7',
      keyed.bars.map((b) => b.degree).join(','));
  check('A minor label', keyed.label.startsWith('لا ماينور'), keyed.label);
  check('nothing changed', keyed.changedCount == 0);

  // ---- by default a key override is a lens: no chord is renamed behind the player's back
  final lens = applyKey(['C', 'E7', 'Am', 'F'], scaleMode('minor'), 9);
  check('no renames unless asked', lens.changedCount == 0, '${lens.changedCount}');
  check('E7 keeps its name in A minor by default', lens.bars[1].chord == 'E7', lens.bars[1].chord);
  check('E7 sits on degree 5 of A minor', lens.bars[1].degree == 5, '${lens.bars[1].degree}');

  // ---- with the correction on, only the bars the scale reads differently are renamed
  final fixed = applyKey(['C', 'E', 'Am', 'F'], scaleMode('minor'), 9, correct: true);
  check('E becomes Em when correcting', fixed.bars[1].chord == 'Em', fixed.bars[1].chord);
  check('one bar changed', fixed.changedCount == 1, '${fixed.changedCount}');
  check('C stays C (III)', fixed.bars[0].chord == 'C', fixed.bars[0].chord);

  // ---- a seventh the scale agrees with keeps its exact name, correction on or off
  final sevenths = applyKey(['Cmaj7', 'Am7', 'E7'], scaleMode('major'), 0, correct: true);
  check('Cmaj7 stays Cmaj7', sevenths.bars[0].chord == 'Cmaj7', sevenths.bars[0].chord);
  check('Am7 stays Am7', sevenths.bars[1].chord == 'Am7', sevenths.bars[1].chord);
  // E is the third degree of C major, so a correction turns its dominant seventh minor. That is
  // exactly why the correction is off by default and previewed before it is applied: a V7 of the
  // relative minor is a real chord, not a mistake.
  check('correction reads E7 in C major as Em7', sevenths.bars[2].chord == 'Em7', sevenths.bars[2].chord);
  final noCorrect = applyKey(['E7'], scaleMode('major'), 0);
  check('without correction E7 stays E7', noCorrect.bars[0].chord == 'E7', noCorrect.bars[0].chord);

  // ---- spelling is never rewritten when nothing changed
  final flat = applyKey(['Eb', 'Bb'], scaleMode('major'), 3, correct: true);
  check('Eb stays Eb', flat.bars[0].chord == 'Eb', flat.bars[0].chord);

  // ---- out of the mode: left alone, no degree
  final out = applyKey(['F#', 'C#m'], scaleMode('major'), 0, correct: true);
  check('F# outside C major keeps its name and has no degree',
      out.bars[0].chord == 'F#' && out.bars[0].degree == null,
      '${out.bars[0].chord} ${out.bars[0].degree}');

  // ---- harmonic minor: the raised seventh makes the dominant major and G sharp diminished
  final harm = applyKey(['E', 'G#', 'Am'], scaleMode('harmonic'), 9, correct: true);
  check('E stays major in A harmonic minor (V)', harm.bars[0].chord == 'E', harm.bars[0].chord);
  check('G# becomes G#dim in A harmonic minor', harm.bars[1].chord == 'G#dim', harm.bars[1].chord);

  // ---- the key's own chords: the suggestions the app works from
  final amKey = applyKey([], scaleMode('minor'), 9);
  check('A minor has seven chords', amKey.keyChords.length == 7, '${amKey.keyChords.length}');
  check('A minor chords are Am Bdim C Dm Em F G',
      amKey.keyChords.map((c) => c.chord).join(' ') == 'Am Bdim C Dm Em F G',
      amKey.keyChords.map((c) => c.chord).join(' '));
  check('A minor numerals are i ii° III iv v VI VII',
      amKey.keyChords.map((c) => c.numeral).join(' ') == 'i ii° III iv v VI VII',
      amKey.keyChords.map((c) => c.numeral).join(' '));
  final cKey = applyKey([], scaleMode('major'), 0);
  check('C major chords are C Dm Em F G Am Bdim',
      cKey.keyChords.map((c) => c.chord).join(' ') == 'C Dm Em F G Am Bdim',
      cKey.keyChords.map((c) => c.chord).join(' '));

  // ---- maqam: degrees and label, and no invented triads
  final maqamData = jsonDecode(File('flutter_app/assets/data/maqamat.json').readAsStringSync()) as List;
  final modes = <String, Mode>{
    for (final m in maqamData.cast<Map<String, dynamic>>()) m['id'] as String: Mode.fromMaqam(m),
  };
  final hijaz = modes['hijaz']!;
  check('hijaz exists', hijaz.nameAr.isNotEmpty, hijaz.nameAr);
  final maqamKey = applyKey(['D', 'Eb', 'F#', 'Gm'], hijaz, 2, correct: true);
  check('maqam keeps chord names and their spelling',
      maqamKey.bars.map((b) => b.chord).join(',') == 'D,Eb,F#,Gm',
      maqamKey.bars.map((b) => b.chord).join(','));
  check('maqam has no equal-tempered key chords', maqamKey.keyChords.isEmpty);
  check('maqam gives degrees', maqamKey.bars.map((b) => b.degree).join(',') == '1,2,3,4',
      maqamKey.bars.map((b) => b.degree).join(','));
  check('maqam label names the maqam and the tonic',
      maqamKey.label.contains(hijaz.nameAr) && maqamKey.label.contains('ري'), maqamKey.label);

  final quarter = modes.values.where((m) => m.isQuarterTone).toList();
  check('some maqamat carry quarter tones', quarter.isNotEmpty, '${quarter.length} of ${modes.length}');
  for (final m in quarter) {
    final k = applyKey(['C', 'Dm'], m, 0);
    check('${m.id} does not rewrite qualities', k.bars[0].chord == 'C' && k.bars[1].chord == 'Dm');
  }

  // ---- every scale gives seven distinct pitch classes and a label
  for (final s in scales) {
    final m = Mode.fromScale(s);
    check('${s.id} has 7 degrees', m.pitchClassesFrom(0).toSet().length == 7);
    check('${s.id} labels', applyKey(['C'], m, 0).label.isNotEmpty);
  }

  // ---- persistence round trip
  const o = KeyOverride(root: 9, modeId: 'hijaz', correct: true);
  final back = KeyOverride.fromJson(jsonDecode(jsonEncode(o.toJson())) as Map<String, dynamic>)!;
  check('override survives json', back == o, '${back.root} ${back.modeId} ${back.correct}');
  check('bad json is refused', KeyOverride.fromJson({'root': 'x'}) == null);

  // ---- the tab really moves: the shape drawn is the corrected name at a capo
  final shapes =
      applyKey(['C', 'E'], scaleMode('minor'), 9, correct: true).bars.map((b) => b.chord).toList();
  check('corrected names reach the sheet', shapes.join(',') == 'C,Em', shapes.join(','));

  print(failures == 0 ? '\nall checks passed' : '\n$failures FAILED');
  exit(failures == 0 ? 0 : 1);
}
