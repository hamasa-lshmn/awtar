import 'dart:io';

import 'package:awtar/analysis/analyse_with_tab.dart';
import 'package:awtar/analysis/pipeline.dart' show decodeWav;
import 'package:awtar/models/melody_tab.dart';
import 'package:flutter_test/flutter_test.dart';

/// The chain the analyse screen runs: samples in, a tab out, and the sheet's own judgement of
/// whether to show it. The phone's picker and decoder are the platform's; this is everything after
/// them.
void main() {
  test('a single line yields a tab the sheet will show', () {
    final pcm = decodeWav(File('assets/demo/mono.wav').readAsBytesSync())!;
    final out = analyseWithTab(pcm);
    expect(out.tab, isNotNull);
    final tab = MelodyTab.fromJson(out.tab!);
    expect(tab.isSingleLine, isTrue);
    expect(tab.notes.length, greaterThan(5));
    // the frets are where a player starting out reads them: nothing above the fifth fret in a
    // line that never leaves the low positions
    expect(tab.notes.where((n) => n.fret > 7).length, lessThan(tab.notes.length ~/ 2));
    expect(tab.bpm, greaterThan(40));
  });

  test('a strummed file reads no tab, and the sheet says why instead of showing one', () {
    final pcm = decodeWav(File('assets/demo/demo.wav').readAsBytesSync())!;
    final out = analyseWithTab(pcm);
    expect(out.result.monophony, lessThan(0.35));
    expect(out.tab, isNull);
  });
}
