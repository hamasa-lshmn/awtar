import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Platform-agnostic audio byte playback interface so audio players and
/// controllers can be unit tested without platform plugins.
abstract interface class AudioOutput {
  Future<void> playBytes(Uint8List wavBytes, {double volume = 0.85});
  Future<void> stop();
  Future<void> dispose();
}

/// Default [AudioOutput] backed by `package:audioplayers`.
class AudioPlayersOutput implements AudioOutput {
  AudioPlayersOutput() : _player = AudioPlayer();

  final AudioPlayer _player;

  @override
  Future<void> playBytes(Uint8List wavBytes, {double volume = 0.85}) async {
    await _player.stop();
    await _player.play(BytesSource(wavBytes), volume: volume);
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}
