import 'dart:isolate';
import 'dart:typed_data';

import 'analyse_with_tab.dart';
import 'pipeline.dart';

/// Result returned by an [AnalysisService] run on mono PCM audio.
class AnalysisRunOutput {
  const AnalysisRunOutput({required this.result, this.tabJson});

  final AnalysisResult result;
  final Map<String, dynamic>? tabJson;
}

/// Abstracts running the heavy audio analysis pipeline so screens and
/// controllers do not couple directly to `Isolate.run`.
abstract interface class AnalysisService {
  Future<AnalysisRunOutput> analysePcm(Float64List pcm);
}

/// Runs [analyseWithTab] off the UI isolate via `Isolate.run`.
class IsolateAnalysisService implements AnalysisService {
  const IsolateAnalysisService();

  @override
  Future<AnalysisRunOutput> analysePcm(Float64List pcm) async {
    final out = await Isolate.run(() => analyseWithTab(pcm));
    return AnalysisRunOutput(result: out.result, tabJson: out.tab);
  }
}

/// Runs [analyseWithTab] synchronously on the current isolate (for tests/CLI).
class SyncAnalysisService implements AnalysisService {
  const SyncAnalysisService();

  @override
  Future<AnalysisRunOutput> analysePcm(Float64List pcm) async {
    final out = analyseWithTab(pcm);
    return AnalysisRunOutput(result: out.result, tabJson: out.tab);
  }
}
