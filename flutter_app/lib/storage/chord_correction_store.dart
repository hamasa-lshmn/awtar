import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/chord_corrections.dart';

/// Keeps the player's chord corrections with the file they belong to.
///
/// The key is the file's identity, not the analysis run: the same recording analysed again tomorrow
/// has to come back with the chords the player fixed, or the corrections are a lie. The phone side
/// is the same small JSON file the key overrides use, so there is no database and no permission.
class ChordCorrectionStore {
  static const _channel = MethodChannel('awtar/state');
  static final Map<String, String> _memory = <String, String>{};

  static String keyFor({String? audioPath, required String title, required double duration}) {
    final source = audioPath == null || audioPath.isEmpty ? 'demo:$title' : audioPath;
    return 'chords:$source:${duration.toStringAsFixed(1)}';
  }

  static Future<ChordCorrections> load(String id) async {
    String? raw;
    try {
      raw = await _channel.invokeMethod<String>('load', {'key': id});
    } on MissingPluginException {
      raw = _memory[id];
    } on PlatformException {
      raw = _memory[id];
    } catch (_) {
      raw = _memory[id];
    }
    if (raw == null || raw.isEmpty) return ChordCorrections.empty;
    try {
      return ChordCorrections.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return ChordCorrections.empty;
    }
  }

  static Future<void> save(String id, ChordCorrections corrections) async {
    final raw = jsonEncode(corrections.toJson());
    _memory[id] = raw;
    try {
      await _channel.invokeMethod<dynamic>('save', {'key': id, 'value': raw});
    } on MissingPluginException {
      // no platform side (web, tests): the in-memory copy is the whole store
    } on PlatformException {
      // a read-only filesystem must not take the screen down
    } catch (_) {
      // nor must a platform that answers with something unexpected
    }
  }
}
