import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// A stretch of a bar with one chord: the whole bar, a half, or a quarter.
class BarChord {
  const BarChord(
      {required this.start,
      required this.end,
      required this.chord,
      required this.confidence,
      this.degree});
  final double start;
  final double end;
  final String chord;
  final double confidence;

  /// Which degree of the chosen key or maqam this segment's chord sits on. A bar can change chord
  /// inside itself, and the two segments need not belong to the mode together: the degree belongs
  /// to the segment, so the sheet can mark each one truthfully.
  final int? degree;

  double get length => end - start;

  factory BarChord.fromJson(Map<String, dynamic> json) => BarChord(
        start: (json['start'] as num).toDouble(),
        end: (json['end'] as num).toDouble(),
        chord: json['chord'] as String,
        confidence: (json['confidence'] as num).toDouble(),
        degree: (json['degree'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        'chord': chord,
        'confidence': confidence,
        if (degree != null) 'degree': degree,
      };
}

/// One bar of the song: which chord, when, and how sure the analysis was.
class Bar {
  const Bar({
    required this.index,
    required this.start,
    required this.end,
    required this.chord,
    required this.confidence,
    this.degree,
    this.chords,
  });

  final int index;
  final double start;
  final double end;
  final String chord;
  final double confidence;

  /// Which degree of the chosen key or maqam this bar's chord sits on, 1..7, when the player has
  /// overridden the key. Null means the analysis' own reading, or a chord outside the mode.
  final int? degree;

  /// The chords this bar holds, in order. One entry for a bar-long chord, two when it changes
  /// halfway, four when it changes on every beat. Null means the bar's single [chord].
  final List<BarChord>? chords;

  List<BarChord> get parts =>
      chords ?? [BarChord(start: start, end: end, chord: chord, confidence: confidence)];

  Bar copyWith({String? chord, int? degree, List<BarChord>? chords}) => Bar(
        index: index,
        start: start,
        end: end,
        chord: chord ?? this.chord,
        confidence: confidence,
        degree: degree ?? this.degree,
        chords: chords ?? this.chords,
      );

  /// Confidence bands. Three levels, and the UI must show the band three ways
  /// (colour + strip pattern + motion), never colour alone.
  ConfidenceBand get band => confidence >= 0.62
      ? ConfidenceBand.sure
      : confidence >= 0.42
          ? ConfidenceBand.unsure
          : ConfidenceBand.guessing;

  factory Bar.fromJson(Map<String, dynamic> json) => Bar(
        index: json['index'] as int,
        start: (json['start'] as num).toDouble(),
        end: (json['end'] as num).toDouble(),
        chord: json['chord'] as String,
        confidence: (json['confidence'] as num).toDouble(),
        chords: (json['chords'] as List?)
            ?.map((e) => BarChord.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'index': index,
        'start': start,
        'end': end,
        'chord': chord,
        'confidence': confidence,
        if (chords != null) 'chords': [for (final c in chords!) c.toJson()],
      };
}

enum ConfidenceBand { sure, unsure, guessing }

class Section {
  const Section({required this.label, required this.start, required this.end});
  final String label;
  final double start;
  final double end;

  factory Section.fromJson(Map<String, dynamic> json) => Section(
        label: json['label'] as String,
        start: (json['start'] as num).toDouble(),
        end: (json['end'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'label': label,
        'start': start,
        'end': end,
      };
}

class MaqamGuess {
  const MaqamGuess({required this.ar, required this.en, required this.tonic, required this.score});
  final String ar;
  final String en;
  final String tonic;
  final double score;

  factory MaqamGuess.fromJson(Map<String, dynamic> json) => MaqamGuess(
        ar: json['ar'] as String,
        en: json['en'] as String,
        tonic: json['tonic'] as String,
        score: (json['score'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'ar': ar,
        'en': en,
        'tonic': tonic,
        'score': score,
      };
}

/// Precomputed analysis of the bundled demo clip.
///
/// The first APK ships this instead of running the pipeline on the phone, so the
/// animations react to real data on the first frame. On-device analysis replaces it
/// only once it is measured at 60 fps on a mid-range device.
class SongAnalysis {
  const SongAnalysis({
    required this.id,
    required this.title,
    required this.duration,
    required this.bpm,
    required this.tempoStable,
    required this.tempoConfidence,
    required this.beats,
    required this.bars,
    required this.key,
    required this.keyConfidence,
    required this.sections,
    required this.maqam,
    required this.note,
  });

  final String id;
  final String title;
  final double duration;
  final double bpm;
  final bool tempoStable;
  final double tempoConfidence;
  final List<double> beats;
  final List<Bar> bars;
  final String key;
  final String keyConfidence;
  final List<Section> sections;
  final List<MaqamGuess> maqam;
  final String note;

  static Future<SongAnalysis> loadAsset(String path) async {
    final raw = await rootBundle.loadString(path);
    return SongAnalysis.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  factory SongAnalysis.fromJson(Map<String, dynamic> json) => SongAnalysis(
        id: json['id'] as String,
        title: json['title'] as String,
        duration: (json['duration'] as num).toDouble(),
        bpm: (json['bpm'] as num).toDouble(),
        tempoStable: json['tempoStable'] as bool,
        tempoConfidence: (json['tempoConfidence'] as num).toDouble(),
        beats: (json['beats'] as List).map((e) => (e as num).toDouble()).toList(),
        bars: (json['bars'] as List).map((e) => Bar.fromJson(e as Map<String, dynamic>)).toList(),
        key: (json['key'] as Map<String, dynamic>)['name'] as String,
        keyConfidence: (json['key'] as Map<String, dynamic>)['confidence'] as String,
        sections: (json['sections'] as List).map((e) => Section.fromJson(e as Map<String, dynamic>)).toList(),
        maqam: (json['maqam'] as List).map((e) => MaqamGuess.fromJson(e as Map<String, dynamic>)).toList(),
        note: json['note'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'duration': duration,
        'bpm': bpm,
        'tempoStable': tempoStable,
        'tempoConfidence': tempoConfidence,
        'beats': beats,
        'bars': [for (final b in bars) b.toJson()],
        'key': {'name': key, 'confidence': keyConfidence},
        'sections': [for (final s in sections) s.toJson()],
        'maqam': [for (final m in maqam) m.toJson()],
        'note': note,
      };

  /// The same song with the player's key override applied: renamed bars, the chosen key, and the
  /// degree each bar sits on.
  SongAnalysis copyWith({List<Bar>? bars, String? key}) => SongAnalysis(
        id: id,
        title: title,
        duration: duration,
        bpm: bpm,
        tempoStable: tempoStable,
        tempoConfidence: tempoConfidence,
        beats: beats,
        bars: bars ?? this.bars,
        key: key ?? this.key,
        keyConfidence: keyConfidence,
        sections: sections,
        maqam: maqam,
        note: note,
      );

  /// The same song with the tempo the sheet shows changed: the bars have already been re-cut on the
  /// player's grid, so the beat the sheet counts is a different one from the analysed beat.
  SongAnalysis withTempo(double bpm, double beatSeconds) => SongAnalysis(
        id: id,
        title: title,
        duration: duration,
        bpm: bpm,
        tempoStable: tempoStable,
        tempoConfidence: tempoConfidence,
        beats: [for (var t = 0.0; t < duration; t += beatSeconds) t],
        bars: bars,
        key: key,
        keyConfidence: keyConfidence,
        sections: sections,
        maqam: maqam,
        note: note,
      );

  /// Binary-search index of the bar containing [position], or -1 when [bars] is empty.
  int barIndexAt(double position) {
    final len = bars.length;
    if (len == 0) return -1;
    if (position < bars.first.start) return 0;
    if (position >= bars.last.end) return len - 1;
    var lo = 0;
    var hi = len - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final b = bars[mid];
      if (position < b.start) {
        hi = mid - 1;
      } else if (position >= b.end) {
        lo = mid + 1;
      } else {
        return mid;
      }
    }
    return hi.clamp(0, len - 1);
  }

  /// Binary-search index of the latest beat at or before [position].
  int beatIndexAt(double position) {
    final len = beats.length;
    if (len == 0) return 0;
    if (position <= beats.first) return 0;
    if (position >= beats.last) return len - 1;
    var lo = 0;
    var hi = len - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (beats[mid] <= position) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return hi.clamp(0, len - 1);
  }

  /// The bar the playhead is in, clamped to the ends.
  ///
  /// A chart rarely starts at exactly 0: the demo's first bar starts at 0.023 s, so a playhead at
  /// 0 was in no bar at all and this answered with the LAST bar, which is how a sheet could read
  /// "Bar 8" at 0:00 and why the pen circle had nothing to sit on at the start of a song.
  Bar? barAt(double position) {
    final idx = barIndexAt(position);
    return idx < 0 ? null : bars[idx];
  }
}
