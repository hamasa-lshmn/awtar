import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../analysis/analysis_service.dart';
import '../audio/audio_output.dart';
import 'song_controller.dart';

/// Factory for [AudioOutput] instances so screens and players can be injected
/// with a fake in tests without touching platform channels.
final audioOutputFactoryProvider = Provider<AudioOutput Function()>(
  (ref) => AudioPlayersOutput.new,
);

/// Service used to run the audio analysis pipeline off the UI thread.
final analysisServiceProvider = Provider<AnalysisService>(
  (ref) => const IsolateAnalysisService(),
);

/// Active song view state (key override, chord corrections, transpose, capo).
final songControllerProvider = NotifierProvider<SongController, SongViewState>(
  SongController.new,
);
