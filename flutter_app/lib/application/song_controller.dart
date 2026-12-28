import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/chord_corrections.dart';
import '../models/song_analysis.dart';
import '../tab/capo.dart';
import '../theory/keys.dart';
import '../theory/regrid.dart';

const _noteNames = [
  'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B',
];

/// Pure immutable view state for [SongController]: key override, chord
/// corrections, bar grid overrides, capo suggestion, and display song.
class SongViewState {
  const SongViewState({
    this.baseSong,
    this.keyOverride,
    this.corrections = ChordCorrections.empty,
    this.beatsPerBar = 4,
    this.firstDownbeat = 0,
    this.transpose = 0,
    this.speed = 1.0,
    this.practice = false,
  });

  final SongAnalysis? baseSong;
  final ({Mode mode, int root, String? maqamId})? keyOverride;
  final ChordCorrections corrections;
  final int beatsPerBar;
  final int firstDownbeat;
  final int transpose;
  final double speed;
  final bool practice;

  /// Effective song with regridding, key override, and user chord corrections applied.
  SongAnalysis? get displaySong {
    final raw = baseSong;
    if (raw == null) return null;
    var effective = (beatsPerBar != 4 || firstDownbeat != 0)
        ? regrid(raw, beatsPerBar: beatsPerBar, firstDownbeat: firstDownbeat)
        : raw;
    final override = keyOverride;
    if (override != null) {
      effective = effective.copyWith(
        key: '${_noteNames[override.root % 12]} ${override.mode.nameEn}',
      );
    }
    return corrections.isEmpty ? effective : corrections.apply(effective);
  }

  /// Suggested guitar capo fret for the current display song.
  CapoSuggestion? get bestCapo {
    final song = displaySong;
    if (song == null || song.bars.isEmpty) return null;
    final chords = <String>[
      for (final b in song.bars)
        for (final p in b.parts) p.chord,
    ];
    if (chords.isEmpty) return null;
    return suggestCapoFor(chords);
  }

  SongViewState copyWith({
    SongAnalysis? baseSong,
    ({Mode mode, int root, String? maqamId})? keyOverride,
    bool clearKeyOverride = false,
    ChordCorrections? corrections,
    int? beatsPerBar,
    int? firstDownbeat,
    int? transpose,
    double? speed,
    bool? practice,
  }) {
    return SongViewState(
      baseSong: baseSong ?? this.baseSong,
      keyOverride:
          clearKeyOverride ? null : (keyOverride ?? this.keyOverride),
      corrections: corrections ?? this.corrections,
      beatsPerBar: beatsPerBar ?? this.beatsPerBar,
      firstDownbeat: firstDownbeat ?? this.firstDownbeat,
      transpose: transpose ?? this.transpose,
      speed: speed ?? this.speed,
      practice: practice ?? this.practice,
    );
  }
}

class SongController extends Notifier<SongViewState> {
  @override
  SongViewState build() => const SongViewState();

  void loadSong(SongAnalysis song) {
    state = SongViewState(baseSong: song);
  }

  void setKeyOverride(Mode mode, int root, {String? maqamId}) {
    state = state.copyWith(
      keyOverride: (mode: mode, root: root, maqamId: maqamId),
    );
  }

  void clearKeyOverride() {
    state = state.copyWith(clearKeyOverride: true);
  }

  void setCorrection(int bar, int part, String? chord) {
    state = state.copyWith(
      corrections: state.corrections.withChord(bar, part, chord),
    );
  }

  void setGrid({int? beatsPerBar, int? firstDownbeat}) {
    state = state.copyWith(
      beatsPerBar: beatsPerBar ?? state.beatsPerBar,
      firstDownbeat: firstDownbeat ?? state.firstDownbeat,
    );
  }

  void setTranspose(int semitones) {
    state = state.copyWith(transpose: semitones.clamp(-6, 6));
  }

  void setSpeed(double speed) {
    state = state.copyWith(speed: speed.clamp(0.5, 1.5));
  }

  void setPractice(bool enabled) {
    state = state.copyWith(practice: enabled);
  }
}
