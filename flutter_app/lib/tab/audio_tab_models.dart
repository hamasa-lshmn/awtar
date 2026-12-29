/// Pure-Dart data models and ASCII tab renderer for Audio-to-Tab transcription.
///
/// Lives under `lib/tab/` with zero Flutter imports so it runs inside background
/// isolates and pure Dart unit tests.
library;

import 'dart:math' as math;

import 'tab.dart' show Tuning, tunings;

/// Transcription strategy chosen by the player.
enum TabTranscriptionMode {
  /// Single-line pitch tracking (YIN CMNDF): ideal for riffs, solos, vocals, oud, and humming.
  melody,

  /// Multi-pitch harmonic salience: ideal for arpeggios, double-stops, and strummed chords.
  polyphonic,
}

/// Preferred fretboard zone for the Viterbi fingering optimizer.
enum TabPosition {
  auto,
  open, // frets 0..4
  mid, // frets 4..9
  high, // frets 7..12
}

/// Playing articulation inferred between consecutive notes on the same string.
enum TabTechnique {
  none,
  hammerOn,
  pullOff,
  slideUp,
  slideDown,
}

/// Configuration knobs for turning PCM audio into a playable tab.
class AudioTabOptions {
  const AudioTabOptions({
    this.mode = TabTranscriptionMode.melody,
    this.tuningId = 'guitar',
    this.position = TabPosition.auto,
    this.octaveShift = 0,
    this.capo = 0,
    this.sensitivity = 0.55,
    this.sampleRate = 22050,
    this.bpmOverride,
  });

  final TabTranscriptionMode mode;
  final String tuningId;
  final TabPosition position;

  /// Shifts transcribed pitches by `octaveShift * 12` semitones before placing on the neck.
  final int octaveShift;
  final int capo;

  /// 0.0 (strict/clean, fewer ghost notes) .. 1.0 (sensitive, catches soft notes).
  final double sensitivity;
  final int sampleRate;
  final double? bpmOverride;

  AudioTabOptions copyWith({
    TabTranscriptionMode? mode,
    String? tuningId,
    TabPosition? position,
    int? octaveShift,
    int? capo,
    double? sensitivity,
    int? sampleRate,
    double? bpmOverride,
  }) =>
      AudioTabOptions(
        mode: mode ?? this.mode,
        tuningId: tuningId ?? this.tuningId,
        position: position ?? this.position,
        octaveShift: octaveShift ?? this.octaveShift,
        capo: capo ?? this.capo,
        sensitivity: sensitivity ?? this.sensitivity,
        sampleRate: sampleRate ?? this.sampleRate,
        bpmOverride: bpmOverride ?? this.bpmOverride,
      );
}

/// One placed note on the tablature grid, ready for canvas painting, synth playback, or export.
class AudioTabNote {
  const AudioTabNote({
    required this.start,
    required this.dur,
    required this.midi,
    required this.stringIndex,
    required this.fret,
    this.confidence = 1.0,
    this.onsetCertain = true,
    this.technique = TabTechnique.none,
  });

  final double start;
  final double dur;

  /// Sounding MIDI pitch (including capo offset).
  final int midi;

  /// 0 = highest/thinnest string (high e on guitar), N-1 = lowest string.
  final int stringIndex;

  /// Fret relative to capo (0 = open string or barred at capo).
  final int fret;
  final double confidence;
  final bool onsetCertain;
  final TabTechnique technique;

  AudioTabNote copyWith({
    double? start,
    double? dur,
    int? midi,
    int? stringIndex,
    int? fret,
    double? confidence,
    bool? onsetCertain,
    TabTechnique? technique,
  }) =>
      AudioTabNote(
        start: start ?? this.start,
        dur: dur ?? this.dur,
        midi: midi ?? this.midi,
        stringIndex: stringIndex ?? this.stringIndex,
        fret: fret ?? this.fret,
        confidence: confidence ?? this.confidence,
        onsetCertain: onsetCertain ?? this.onsetCertain,
        technique: technique ?? this.technique,
      );
}

/// Complete output of an Audio-to-Tab run.
class AudioTabResult {
  const AudioTabResult({
    required this.notes,
    required this.bpm,
    required this.duration,
    required this.tuningId,
    required this.capo,
    required this.mode,
    required this.position,
    required this.unplacedCount,
    this.beatsPerBar = 4,
  });

  final List<AudioTabNote> notes;
  final double bpm;
  final double duration;
  final String tuningId;
  final int capo;
  final TabTranscriptionMode mode;
  final TabPosition position;
  final int unplacedCount;
  final int beatsPerBar;

  Tuning get tuning => tunings[tuningId] ?? tunings['guitar']!;
  double get barDuration => (60.0 / math.max(40.0, bpm)) * beatsPerBar;
  int get barCount => math.max(1, (duration / barDuration).ceil());

  /// Returns all valid `(stringIndex, fret)` placements for [midi] on this tuning + capo.
  List<({int stringIndex, int fret})> alternatePositionsFor(int midi) {
    final t = tuning;
    final out = <({int stringIndex, int fret})>[];
    for (var s = 0; s < t.strings.length; s++) {
      final fret = midi - (t.strings[s] + capo);
      if (fret >= 0 && fret <= t.maxFret) {
        out.add((stringIndex: s, fret: fret));
      }
    }
    return out;
  }

  /// Cycles note at [noteIndex] to the next playable string/fret position for the same pitch,
  /// avoiding collisions with simultaneous notes on the same string.
  AudioTabResult cycleNotePosition(int noteIndex) {
    if (noteIndex < 0 || noteIndex >= notes.length) return this;
    final target = notes[noteIndex];
    final alts = alternatePositionsFor(target.midi);
    if (alts.length <= 1) return this;

    final usedStrings = <int>{};
    for (var i = 0; i < notes.length; i++) {
      if (i == noteIndex) continue;
      if ((notes[i].start - target.start).abs() < 0.04) {
        usedStrings.add(notes[i].stringIndex);
      }
    }
    final curIdx = alts.indexWhere(
      (a) => a.stringIndex == target.stringIndex && a.fret == target.fret,
    );
    for (var step = 1; step <= alts.length; step++) {
      final cand = alts[(curIdx + step) % alts.length];
      if (!usedStrings.contains(cand.stringIndex)) {
        final next = List<AudioTabNote>.from(notes);
        next[noteIndex] = target.copyWith(
          stringIndex: cand.stringIndex,
          fret: cand.fret,
          technique: TabTechnique.none,
        );
        return AudioTabResult(
          notes: next,
          bpm: bpm,
          duration: duration,
          tuningId: tuningId,
          capo: capo,
          mode: mode,
          position: position,
          unplacedCount: unplacedCount,
          beatsPerBar: beatsPerBar,
        );
      }
    }
    return this;
  }

  /// Removes a stray/ghost note at [noteIndex].
  AudioTabResult removeNoteAt(int noteIndex) {
    if (noteIndex < 0 || noteIndex >= notes.length) return this;
    final next = List<AudioTabNote>.from(notes)..removeAt(noteIndex);
    return AudioTabResult(
      notes: next,
      bpm: bpm,
      duration: duration,
      tuningId: tuningId,
      capo: capo,
      mode: mode,
      position: position,
      unplacedCount: unplacedCount,
      beatsPerBar: beatsPerBar,
    );
  }
}

/// Renders an [AudioTabResult] as crisp guitarist-standard ASCII tablature grouped into
/// readable 4-bar systems with `h`, `p`, `/`, `\` technique prefixes and BPM/capo metadata.
String renderAudioTabAscii(
  AudioTabResult tab, {
  int barsPerLine = 4,
  int subdivision = 4,
}) {
  final t = tab.tuning;
  final colsPerBar = tab.beatsPerBar * subdivision;
  final slotSec = tab.barDuration / colsPerBar;
  final totalBars = tab.barCount;
  final totalCols = totalBars * colsPerBar;

  // Quantize each note to its nearest sixteenth column, avoiding string overwrite.
  final grid = List<Map<int, AudioTabNote>>.generate(totalCols, (_) => {});
  for (final n in tab.notes) {
    final col = (n.start / slotSec).round().clamp(0, totalCols - 1);
    final existing = grid[col][n.stringIndex];
    if (existing == null || n.confidence > existing.confidence) {
      grid[col][n.stringIndex] = n;
    }
  }

  String techPrefix(TabTechnique tech) => switch (tech) {
        TabTechnique.hammerOn => 'h',
        TabTechnique.pullOff => 'p',
        TabTechnique.slideUp => '/',
        TabTechnique.slideDown => r'\',
        TabTechnique.none => '-',
      };

  final out = <String>[
    '${t.nameEn} · ${tab.bpm.round()} BPM${tab.capo > 0 ? ' · Capo ${tab.capo}' : ''}',
    '',
  ];

  for (var startBar = 0; startBar < totalBars; startBar += barsPerLine) {
    final endBar = math.min(totalBars, startBar + barsPerLine);
    final header = StringBuffer('   ');
    for (var b = startBar; b < endBar; b++) {
      final tag = 'M${b + 1}';
      header.write('|');
      header.write(tag);
      final pad = colsPerBar * 3 - tag.length;
      if (pad > 0) header.write(' ' * pad);
    }
    header.write('|');
    out.add(header.toString());

    for (var s = 0; s < t.strings.length; s++) {
      final line = StringBuffer('${t.labels[s].padRight(2)} ');
      for (var b = startBar; b < endBar; b++) {
        line.write('|');
        for (var c = 0; c < colsPerBar; c++) {
          final col = b * colsPerBar + c;
          final n = grid[col][s];
          if (n == null) {
            line.write('---');
          } else {
            final pre = techPrefix(n.technique);
            final fStr = '${n.fret}';
            if (fStr.length == 1) {
              line.write('$pre$fStr-');
            } else {
              line.write('$pre$fStr');
            }
          }
        }
      }
      line.write('|');
      out.add(line.toString());
    }
    out.add('');
  }

  return out.join('\n').trimRight();
}
