part of '../reference_screen.dart';

class _ScaleFretboardPainter extends CustomPainter {
  _ScaleFretboardPainter({
    required this.tuningId,
    required this.pitchClasses,
    required this.root,
    this.litPitchClass,
    this.quarterPitchClasses = const {},
  });
  final String tuningId;
  final Set<int> pitchClasses;
  final int root;
  final int? litPitchClass;

  /// Pitch classes whose maqam degree is not on any fret. Drawn with an outer accent ring: the fret
  /// beside it is the nearest thing the instrument has, not the note itself.
  final Set<int> quarterPitchClasses;

  @override
  void paint(Canvas canvas, Size size) {
    final tuning = tunings[tuningId] ?? tunings['guitar']!;
    final strings = tuning.strings;
    const frets = 12;
    const cols = frets + 1; // column 0 = open strings, columns 1..12 = frets 1..12
    const left = 14.0;
    final right = size.width - 8;
    const top = 10.0;
    final gap = (size.height - 20) / (strings.length - 1);
    final fretW = (right - left) / cols;

    // the neck (from the nut at left + fretW to fret 12 at right)
    canvas.drawRect(
      Rect.fromLTRB(left + fretW, top - 6, right, top + gap * (strings.length - 1) + 6),
      Paint()..color = kInk.withValues(alpha: 0.03),
    );
    // Nut at column boundary 1 (separating open string column 0 from fret 1), wires at 2..13
    for (var col = 1; col <= cols; col++) {
      final x = left + col * fretW;
      final isNut = col == 1;
      canvas.drawLine(
        Offset(x, top - 6),
        Offset(x, top + gap * (strings.length - 1) + 6),
        Paint()
          ..strokeWidth = isNut ? 2.2 : 0.7
          ..color = kInk.withValues(alpha: isNut ? 0.65 : 0.28),
      );
    }
    for (var s = 0; s < strings.length; s++) {
      final y = top + s * gap;
      canvas.drawLine(
        Offset(left, y),
        Offset(right, y),
        Paint()
          ..strokeWidth = 0.6 + s * 0.12
          ..color = kInk.withValues(alpha: 0.55),
      );
    }

    for (var s = 0; s < strings.length; s++) {
      for (var f = 0; f <= frets; f++) {
        final pc = (strings[s] + f) % 12;
        if (!pitchClasses.contains(pc)) continue;
        // f == 0 sits at center of open-string column 0; f == 1..12 sits inside fret cell f.
        final x = left + (f + 0.5) * fretW;
        final y = top + s * gap;
        final isRoot = pc == root;
        final isLit = litPitchClass != null && pc == litPitchClass;
        final isQuarter = quarterPitchClasses.contains(pc);
        if (isLit) {
          canvas.drawCircle(Offset(x, y), 8.4,
              Paint()..color = kAccent.withValues(alpha: 0.18));
        }
        canvas.drawCircle(
          Offset(x, y),
          isRoot ? 5.2 : 3.4,
          Paint()
            ..style = isQuarter && !isRoot ? PaintingStyle.stroke : PaintingStyle.fill
            ..strokeWidth = 1.4
            ..color = isRoot
                ? kAccent
                : (isLit || isQuarter ? kAccent : kInk.withValues(alpha: 0.55)),
        );
        if (isQuarter) {
          canvas.drawCircle(
            Offset(x, y),
            isRoot ? 9.2 : 6.6,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.0
              ..color = kAccent.withValues(alpha: 0.75),
          );
        }
        if (isRoot) {
          canvas.drawCircle(
            Offset(x, y),
            7.4,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.9
              ..color = kAccent.withValues(alpha: 0.5),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ScaleFretboardPainter old) =>
      old.tuningId != tuningId ||
      old.root != root ||
      old.litPitchClass != litPitchClass ||
      !setEquals(old.quarterPitchClasses, quarterPitchClasses) ||
      !setEquals(old.pitchClasses, pitchClasses);
}
