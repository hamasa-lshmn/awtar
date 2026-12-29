import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/audio_output.dart';
import '../audio/chord_synth.dart';

/// Plays a sequence of notes, one at a time, and tells the screen which index is sounding so the
/// fretboard can light it. Used for scales and maqamat: hearing the half-flat degrees is the point.
class NoteSequencePlayer {
  NoteSequencePlayer({required this.onIndex, AudioOutput? output})
      : _output = output ?? AudioPlayersOutput();

  final void Function(int index) onIndex;
  final AudioOutput _output;

  bool _playing = false;
  bool _stopped = false;
  bool _disposed = false;

  bool get playing => _playing;

  /// [frequencies] in hertz, [msPerNote] per note. Ascending then descending is the caller's job.
  Future<void> play(List<double> frequencies, {int msPerNote = 420}) async {
    stop();
    _stopped = false;
    _playing = true;
    for (var i = 0; i < frequencies.length; i++) {
      if (_stopped) return;
      onIndex(i);
      try {
        await _output.playBytes(
          ChordSynth.tone(frequencies[i], duration: msPerNote / 1000 * 1.4),
          volume: 0.85,
        );
      } catch (_) {
        // a device that refuses audio must not stop the sequence
      }
      if (_stopped) return;
      await Future<void>.delayed(Duration(milliseconds: msPerNote));
    }
    _playing = false;
    if (!_stopped && !_disposed) onIndex(-1);
  }

  void stop() {
    _stopped = true;
    _playing = false;
    _output.stop();
    // a screen that is going away must not be told to rebuild: dispose() calls stop(), and a
    // setState on a widget that is being unmounted is an error
    if (!_disposed) onIndex(-1);
  }

  void dispose() {
    _disposed = true;
    stop();
    _output.dispose();
  }
}

/// A single note, for tapping one degree.
Future<void> playOneNote(double hz, {AudioOutput? output}) async {
  final owned = output == null;
  final player = output ?? AudioPlayersOutput();
  try {
    await player.playBytes(ChordSynth.tone(hz, duration: 1.0), volume: 0.85);
    await Future<void>.delayed(const Duration(milliseconds: 900));
  } catch (_) {
    // ignore a device without audio
  } finally {
    if (owned) await player.dispose();
  }
}

/// A dot on the fretboard that can be lit.
class LitNote {
  const LitNote({required this.stringIndex, required this.fret, required this.pitchClass});
  final int stringIndex;
  final int fret;
  final int pitchClass;
}

/// Where a pitch class sits on the neck of a tuning, as string/fret pairs.
List<LitNote> positionsOf(int pitchClass, List<int> openStrings) {
  final out = <LitNote>[];
  for (var s = 0; s < openStrings.length; s++) {
    for (var f = 0; f <= 12; f++) {
      if ((openStrings[s] + f) % 12 == pitchClass) {
        out.add(LitNote(stringIndex: s, fret: f, pitchClass: pitchClass));
      }
    }
  }
  return out;
}

/// The widget wrapper the screens use to keep the player's lifetime tied to the screen.
mixin NoteSequenceMixin<T extends StatefulWidget> on State<T> {
  late final NoteSequencePlayer sequence = NoteSequencePlayer(onIndex: (i) => onLitIndex(i));
  void onLitIndex(int index);

  @override
  void dispose() {
    sequence.dispose();
    super.dispose();
  }
}
