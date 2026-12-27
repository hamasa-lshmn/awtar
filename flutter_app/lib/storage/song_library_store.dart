import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/envelope.dart';
import '../models/melody_tab.dart';
import '../models/song_analysis.dart';

class SavedSongEntry {
  const SavedSongEntry({
    required this.id,
    required this.song,
    required this.envelope,
    this.audioPath,
    this.tab,
    required this.savedAtMs,
  });

  final String id;
  final SongAnalysis song;
  final Envelope envelope;
  final String? audioPath;
  final MelodyTab? tab;
  final int savedAtMs;

  factory SavedSongEntry.fromJson(Map<String, dynamic> json) => SavedSongEntry(
        id: json['id'] as String,
        song: SongAnalysis.fromJson(json['song'] as Map<String, dynamic>),
        envelope: Envelope.fromJson(json['envelope'] as Map<String, dynamic>),
        audioPath: json['audioPath'] as String?,
        tab: json['tab'] == null
            ? null
            : MelodyTab.fromJson(json['tab'] as Map<String, dynamic>),
        savedAtMs: (json['savedAtMs'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'song': song.toJson(),
        'envelope': envelope.toJson(maxPoints: 500),
        if (audioPath != null && audioPath!.isNotEmpty) 'audioPath': audioPath,
        if (tab != null) 'tab': tab!.toJson(),
        'savedAtMs': savedAtMs,
      };
}

/// Persists recently analysed recordings via the atomic `awtar/state` store so closing the app
/// never throws away the musician's analysed charts, envelopes, or tabs.
class SongLibraryStore {
  static const _channel = MethodChannel('awtar/state');
  static const _key = 'library:v1';
  static const int maxEntries = 15;
  static String? _memory;

  static void clearForTest() {
    _memory = null;
  }

  static Future<List<SavedSongEntry>> loadAll() async {
    String? raw;
    try {
      raw = await _channel.invokeMethod<String>('load', {'key': _key});
    } on MissingPluginException {
      raw = _memory;
    } on PlatformException {
      raw = _memory;
    } catch (_) {
      raw = _memory;
    }
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return [
        for (final item in list)
          if (item is Map<String, dynamic>) SavedSongEntry.fromJson(item)
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveEntry({
    required SongAnalysis song,
    required Envelope envelope,
    String? audioPath,
    MelodyTab? tab,
  }) async {
    final id = (audioPath != null && audioPath.isNotEmpty)
        ? '$audioPath:${song.duration.toStringAsFixed(1)}'
        : '${song.title}:${song.duration.toStringAsFixed(1)}';
    final existing = await loadAll();
    final updated = <SavedSongEntry>[
      SavedSongEntry(
        id: id,
        song: song,
        envelope: envelope,
        audioPath: audioPath,
        tab: tab,
        savedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
      for (final e in existing)
        if (e.id != id) e,
    ];
    if (updated.length > maxEntries) {
      updated.removeRange(maxEntries, updated.length);
    }
    final raw = jsonEncode([for (final e in updated) e.toJson()]);
    _memory = raw;
    try {
      await _channel.invokeMethod<dynamic>('save', {'key': _key, 'value': raw});
    } on MissingPluginException {
      // web / tests keep in-memory copy
    } on PlatformException {
      // read-only filesystem must not crash analysis flow
    } catch (_) {}
  }
}
