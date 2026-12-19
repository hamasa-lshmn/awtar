import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/song_analysis.dart';
import '../theory/keys.dart';

/// Keeps the player's key and maqam choice with the song it was made for.
///
/// On the phone this writes one small JSON object in the app's private files directory through
/// the platform channel (no extra package, no storage permission). Anywhere the channel is not
/// there — the web build used for captures, a widget test — it keeps the same values in memory,
/// so the screen behaves identically for the length of a session.
class SongKeyStore {
  static const _channel = MethodChannel('awtar/state');
  static final Map<String, String> _memory = <String, String>{};

  /// A stable identity for a song: the analysis id alone is shared by every analysed file.
  static String keyFor(SongAnalysis song) =>
      'key:${song.id}:${song.title}:${song.duration.toStringAsFixed(1)}:${song.bars.length}';

  static Future<KeyOverride?> load(SongAnalysis song) async {
    final id = keyFor(song);
    String? raw;
    try {
      raw = await _channel.invokeMethod<String>('load', {'key': id});
    } on MissingPluginException {
      raw = _memory[id];
    } on PlatformException {
      raw = _memory[id];
    }
    if (raw == null || raw.isEmpty) return null;
    try {
      return KeyOverride.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(SongAnalysis song, KeyOverride? override) async {
    final id = keyFor(song);
    if (override == null) {
      _memory.remove(id);
      await _call('remove', id, null);
      return;
    }
    final raw = jsonEncode(override.toJson());
    _memory[id] = raw;
    await _call('save', id, raw);
  }

  static Future<void> _call(String method, String key, String? value) async {
    try {
      await _channel.invokeMethod<dynamic>(method, {'key': key, 'value': value});
    } on MissingPluginException {
      // no platform side (web, tests): the in-memory copy is the whole store
    } on PlatformException {
      // a read-only or full filesystem must not take the screen down
    }
  }
}
