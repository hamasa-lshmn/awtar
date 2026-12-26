// How long the app's analysis path takes on a file of a real song's length, timed on this machine.
//
//   dart --packages=flutter_app/.dart_tool/package_config.json run tools/time_path.dart <file>...
//
// The decode step is ffmpeg here; on the phone it is Android's MediaCodec. The analysis, the melody
// line and the tab are the app's own code, run exactly as the analyse screen runs them.
import 'dart:io';
import 'dart:typed_data';

import '../flutter_app/lib/analysis/analyse_with_tab.dart';
import '../flutter_app/lib/analysis/pipeline.dart';

Future<void> main(List<String> args) async {
  for (final path in args) {
    final pcmFile = File('/tmp/time-path.f32');
    final ff = await Process.run('ffmpeg', [
      '-v', 'error', '-y', '-i', path,
      '-ac', '1', '-ar', '22050', '-f', 'f32le', pcmFile.path,
    ]);
    if (ff.exitCode != 0) {
      stdout.writeln('DECODE FAILED $path');
      continue;
    }
    final bytes = pcmFile.readAsBytesSync();
    final samples = Float32List.view(bytes.buffer, bytes.offsetInBytes, bytes.length ~/ 4);
    final pcm = Float64List(samples.length);
    for (var i = 0; i < samples.length; i++) {
      pcm[i] = samples[i];
    }
    final seconds = pcm.length / 22050;

    // a warm-up pass first: the first analyse of a process pays for JIT, and timing that would
    // report the compiler rather than the pipeline
    Analyzer().analyse(pcm);

    var bestA = 1 << 30;
    late AnalysisResult r;
    for (var i = 0; i < 3; i++) {
      final sw = Stopwatch()..start();
      r = Analyzer().analyse(pcm);
      sw.stop();
      if (sw.elapsedMilliseconds < bestA) bestA = sw.elapsedMilliseconds;
    }

    var bestB = 1 << 30;
    late Map<String, dynamic>? tab;
    for (var i = 0; i < 3; i++) {
      final sw = Stopwatch()..start();
      final out = analyseWithTab(pcm);
      sw.stop();
      tab = out.tab;
      if (sw.elapsedMilliseconds < bestB) bestB = sw.elapsedMilliseconds;
    }

    final name = path.split('/').last;
    stdout.writeln('$name  ${seconds.toStringAsFixed(1)}s audio, ${r.bars.length} bars');
    stdout.writeln('  analyse        $bestA ms   (best of 3, after a warm-up pass)');
    stdout.writeln('  analyse + tab  $bestB ms   (tab ${tab == null ? 'skipped' : 'built'})');
  }
}
