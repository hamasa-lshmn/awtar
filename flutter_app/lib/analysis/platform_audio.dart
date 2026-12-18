import 'dart:typed_data';

import 'package:flutter/services.dart';

/// The platform audio decoder, behind a method channel.
///
/// Android's own MediaExtractor/MediaCodec do the decoding, so there is no bundled decoder and no
/// licence question. Whatever the phone can play, this can read; the formats that actually work are
/// reported by [describe] rather than assumed.
class PickedAudio {
  const PickedAudio({required this.path, required this.name, required this.extension});
  final String path;
  final String name;
  final String extension;
}

class PlatformAudio {
  static const MethodChannel _channel = MethodChannel('awtar/decode');

  /// Decode a file to mono PCM at [targetRate]. Throws with the platform's message on failure.
  static Future<Float32List> decodePcm(String path, {int targetRate = 22050}) async {
    final result = await _channel.invokeMethod<Float32List>('decodePcm', {
      'path': path,
      'targetRate': targetRate,
    });
    if (result == null) throw StateError('decoder returned nothing');
    return result;
  }

  /// Open the system document picker for audio and return the path of a local copy, or null if
  /// the user cancels. No third-party picker and no storage permission: the platform copies the
  /// chosen file into the app's own cache.
  static Future<PickedAudio?> pickAudio() async {
    final map = await _channel.invokeMapMethod<String, dynamic>('pickAudio');
    if (map == null) return null;
    return PickedAudio(
      path: map['path'] as String,
      name: (map['name'] as String?) ?? (map['path'] as String).split('/').last,
      extension: (map['extension'] as String?) ?? '',
    );
  }

  /// Pick any file (a score): same picker, no mime filter.
  static Future<PickedAudio?> pickFile() async {
    final map = await _channel.invokeMapMethod<String, dynamic>('pickFile');
    if (map == null) return null;
    return PickedAudio(
      path: map['path'] as String,
      name: (map['name'] as String?) ?? (map['path'] as String).split('/').last,
      extension: (map['extension'] as String?) ?? '',
    );
  }

  /// What the platform thinks the file is: mime, sample rate, channels, duration.
  static Future<Map<String, dynamic>> describe(String path) async {
    final result = await _channel.invokeMapMethod<String, dynamic>('describe', {'path': path});
    return result ?? const {};
  }
}
