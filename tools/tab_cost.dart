// What reading a tab off the audio costs on top of the analysis, on the same samples.
import 'dart:io';

import '../flutter_app/lib/analysis/pipeline.dart';
import '../flutter_app/lib/audio/melody.dart';
import '../flutter_app/lib/tab/tab.dart' as tablib;

void main(List<String> args) {
  final path = args.isEmpty ? '/tmp/edge/long600.wav' : args[0];
  final pcm = decodeWav(File(path).readAsBytesSync())!;
  final a = Analyzer();
  final t0 = DateTime.now();
  final result = a.analyse(pcm);
  final t1 = DateTime.now();
  final melody = transcribeMelody(pcm);
  final tab = tablib.buildTab(melody.map((n) => n.toNote()).toList(), 'guitar', bpm: result.bpm);
  final t2 = DateTime.now();
  stdout.writeln('$path ${(pcm.length / 44100).toStringAsFixed(1)}s audio: '
      'analysis ${(t1.difference(t0).inMilliseconds)} ms, '
      'tab ${(t2.difference(t1).inMilliseconds)} ms, '
      'monophony ${(100 * result.monophony).toStringAsFixed(1)}%, '
      'notes ${melody.length} -> ${tab.noteCount}, singleLine ${result.monophony >= 0.35}');
}
