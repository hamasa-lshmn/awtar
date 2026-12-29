part of '../ear_screen.dart';

enum _Kind { note, interval, quality, degree, maqam }

const _levels = <_Kind>[
  _Kind.note,
  _Kind.interval,
  _Kind.quality,
  _Kind.degree,
  _Kind.maqam
];


const _notes = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B'
];
const _openStrings = [
  64,
  59,
  55,
  50,
  45,
  40
]; // thin e on top, low E at the bottom
const _stringLabels = ['e', 'B', 'G', 'D', 'A', 'E'];

const _intervals = earIntervals;
const _qualities = earQualities;
const _maqamNames = earMaqamat;

class _Question {
  _Question({
    required this.kind,
    required this.midis,
    required this.answer,
    this.contextMidis,
    this.centsOffsets,
    this.options = const [],
    this.hint,
    this.anchor,
  });

  final _Kind kind;
  final List<int> midis;
  /// Optional tonic chord played first to establish the tonal center (Level 4).
  final List<int>? contextMidis;
  /// Optional cents offsets from `midis.first` for microtonal maqam playback (e.g. 150c, 350c, 1050c).
  final List<double>? centsOffsets;
  final String answer;
  final List<String> options;
  /// The line above the neck, built from the strings at paint time: a hint fixed in one language
  /// would stay Arabic in an English screen.
  final String Function(Strings)? hint;

  /// The note already shown on the neck (interval level), so the player answers the distance.
  final int? anchor;
}
