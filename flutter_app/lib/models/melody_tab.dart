import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// One fret number from the audio: where on the neck, and when.
class MelodyTabNote {
  const MelodyTabNote({
    required this.start,
    required this.string,
    required this.fret,
    required this.midi,
  });

  final double start;
  final int string;
  final int fret;
  final int midi;

  factory MelodyTabNote.fromJson(Map<String, dynamic> json) => MelodyTabNote(
        start: (json['start'] as num).toDouble(),
        string: json['string'] as int,
        fret: json['fret'] as int,
        midi: json['midi'] as int,
      );
}

/// Tab read from the audio: the top line transcribed, then placed on the neck.
///
/// This is a reading, not a transcription, and the screen says so. It only earns its place on
/// single-line material — a riff, a melody, an intro. On a strummed recording the loudest pitch is
/// one note of the chord, so there is no line to read and the panel must not appear.
class MelodyTab {
  const MelodyTab({
    required this.bpm,
    required this.notes,
    required this.tempoUncertain,
    required this.singleLine,
  });

  final double bpm;
  final List<MelodyTabNote> notes;

  /// The analysis' own judgement that the material is one line: the share of frames whose chroma
  /// sits mostly in a single pitch class. A single voice is high, a strummed chord is near zero.
  final bool singleLine;

  /// True when the tempo or the bar grid is not trusted, in which case the panel says so instead of
  /// drawing a confident grid.
  final bool tempoUncertain;

  /// Notes per second. A strummed chord gives the transcriber a handful of blips; a played line
  /// gives a steady stream. This is the cheap test that decides whether the panel is offered at
  /// all, and it is deliberately conservative.
  bool get isSingleLine => singleLine && notes.length >= 6;

  static Future<MelodyTab> loadAsset(String path) async {
    final raw = await rootBundle.loadString(path);
    return MelodyTab.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  factory MelodyTab.fromJson(Map<String, dynamic> json) => MelodyTab(
        bpm: (json['bpm'] as num).toDouble(),
        tempoUncertain: json['tempoUncertain'] as bool? ?? false,
        singleLine: json['singleLine'] as bool? ?? false,
        notes: [
          for (final n in (json['notes'] as List))
            MelodyTabNote.fromJson(n as Map<String, dynamic>)
        ],
      );
}
