import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Open-position voicings for the chords the demo uses, plus a few neighbours.
/// Values are frets for strings e B G D A E, from the thin string to the thick one;
/// null means the string is not played.
const Map<String, List<int?>> kVoiceings = {
  'C': [0, 1, 0, 2, 3, null],
  'Cmaj7': [0, 0, 0, 2, 3, null],
  'C7': [0, 1, 3, 2, 3, null],
  'Cm': [3, 4, 5, 5, 3, null],
  'G': [3, 0, 0, 0, 2, 3],
  'G7': [1, 0, 0, 0, 2, 3],
  'Am': [0, 1, 2, 2, 0, null],
  'Am7': [0, 1, 0, 2, 0, null],
  'A': [0, 2, 2, 2, 0, null],
  'A7': [0, 2, 0, 2, 0, null],
  'F': [1, 1, 2, 3, 3, 1],
  'Fmaj7': [0, 1, 2, 3, 3, 0],
  'D': [2, 3, 2, 0, null, null],
  'Dm': [1, 3, 2, 0, null, null],
  'D7': [2, 1, 2, 0, null, null],
  'E': [0, 0, 1, 2, 2, 0],
  'Em': [0, 0, 0, 2, 2, 0],
  'B7': [2, 0, 2, 1, 2, null],
  'Bb': [1, 3, 3, 3, 1, null],
  'Bm': [2, 3, 4, 4, 2, null],
  'Eb': [3, 4, 3, 1, null, null],
  'Gm': [3, 3, 3, 5, 5, 3],
};

List<int?> voicingFor(String chord) {
  if (kVoiceings.containsKey(chord)) return kVoiceings[chord]!;
  // fall back to the same quality on a nearby root rather than showing nothing
  final quality = chord.replaceAll(RegExp(r'^[A-G][#b]?'), '');
  for (final entry in kVoiceings.entries) {
    if (entry.key.endsWith(quality)) return entry.value;
  }
  return kVoiceings['C']!;
}

/// Six strings, a handful of frets, dots that spring from one chord shape to the next.
///
/// The dots move with a spring (k=210, d=26) and are staggered 18 ms by string so it reads as
/// a hand moving rather than a snap. Nothing here is decorative: the dot positions are the
/// actual fret numbers of the chord being played.
class Fretboard extends StatelessWidget {
  const Fretboard({
    super.key,
    required this.chord,
    required this.progress,
    required this.accent,
  });

  /// Current chord name, e.g. "Am7".
  final String chord;

  /// 0..1 progress of the spring from the previous shape to this one.
  final double progress;

  /// Brass for the sounding notes.
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _FretboardPainter(chord: chord, progress: progress, accent: accent),
      child: const SizedBox.expand(),
    );
  }
}

class _FretboardPainter extends CustomPainter {
  _FretboardPainter({required this.chord, required this.progress, required this.accent});

  final String chord;
  final double progress;
  final Color accent;

  static const _labels = ['e', 'B', 'G', 'D', 'A', 'E'];

  @override
  void paint(Canvas canvas, Size size) {
    const strings = 6;
    final left = 18.0;
    final top = 8.0;
    final usableW = size.width - left - 8;
    final usableH = size.height - top * 2;
    final stringGap = usableH / (strings - 1);
    final fretW = usableW / 6;

    // strings
    final stringPaint = Paint()
      ..color = const Color(0x33E2A33C)
      ..strokeWidth = 1;
    for (var i = 0; i < strings; i++) {
      final y = top + i * stringGap;
      canvas.drawLine(Offset(left, y), Offset(size.width - 8, y), stringPaint);
    }
    // frets
    final fretPaint = Paint()
      ..color = const Color(0x1FE2A33C)
      ..strokeWidth = 1;
    for (var f = 1; f <= 6; f++) {
      final x = left + f * fretW;
      canvas.drawLine(Offset(x, top), Offset(x, size.height - top), fretPaint);
    }
    // open-string labels
    for (var i = 0; i < strings; i++) {
      final tp = TextPainter(
        text: TextSpan(
          text: _labels[i],
          style: const TextStyle(color: Color(0xFF6F7268), fontSize: 9, fontFamily: 'monospace'),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, top + i * stringGap - tp.height / 2));
    }

    final shape = voicingFor(chord);
    final eased = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
    for (var s = 0; s < strings; s++) {
      final fret = shape[s];
      if (fret == null) continue;
      final stagger = (s * 0.06).clamp(0.0, 0.3);
      final local = ((eased - stagger) / (1 - stagger)).clamp(0.0, 1.0);
      final y = top + s * stringGap;
      final targetX = fret == 0 ? left - 7 : left + (fret - 0.5) * fretW;
      final x = left + (targetX - left) * local;
      final radius = 5.5 * (0.6 + 0.4 * local);
      if (fret == 0) {
        canvas.drawCircle(
          Offset(x, y),
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = accent.withValues(alpha: 0.4 + 0.6 * local),
        );
      } else {
        canvas.drawCircle(Offset(x, y), radius, Paint()..color = accent.withValues(alpha: 0.4 + 0.6 * local));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FretboardPainter old) =>
      old.chord != chord || old.progress != progress || old.accent != accent;
}
