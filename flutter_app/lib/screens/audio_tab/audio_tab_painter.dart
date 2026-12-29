part of '../audio_tab_screen.dart';

/// 60–120 Hz playback clock driving the interactive tab canvas & live neck strip directly
/// without triggering full-screen `setState()` rebuilds.
class _TabClock extends ChangeNotifier {
  double position = 0.0;
  List<AudioTabNote> activeNotes = const [];

  void update(double pos, List<AudioTabNote> active) {
    position = pos;
    activeNotes = active;
    notifyListeners();
  }
}

/// Interactive horizontal 4/6-string tablature staff painter with barlines, beat ticks,
/// paper-backed fret pills, hammer-on/pull-off/slide connectors, selection halo, and
/// smooth 60fps pencil playhead.
class _AudioTabCanvasPainter extends CustomPainter {
  _AudioTabCanvasPainter({
    required this.tab,
    required this.clock,
    required this.pxPerSec,
    required this.selectedIndex,
  }) : super(repaint: clock);

  final AudioTabResult tab;
  final _TabClock clock;
  final double pxPerSec;
  final int? selectedIndex;

  static const double leftMargin = 34.0;
  static const double topPad = 24.0;
  static const double stringGap = 24.0;

  static double canvasHeight(int stringCount) =>
      topPad + (stringCount - 1) * stringGap + 26.0;

  static double canvasWidth(AudioTabResult tab, double pxPerSec, double minWidth) =>
      math.max(minWidth, leftMargin + math.max(tab.duration, tab.barDuration) * pxPerSec + 44.0);

  /// Finds the index of the note nearest [tap], or null if tapping empty space.
  static int? hitTestNote(AudioTabResult tab, Offset tap, double pxPerSec) {
    int? bestIdx;
    var bestDistSq = 22.0 * 22.0;
    for (var i = 0; i < tab.notes.length; i++) {
      final n = tab.notes[i];
      final x = leftMargin + n.start * pxPerSec;
      final y = topPad + n.stringIndex * stringGap;
      final dx = tap.dx - x;
      final dy = tap.dy - y;
      final d2 = dx * dx + dy * dy;
      if (d2 < bestDistSq) {
        bestDistSq = d2;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = tab.tuning;
    final nStrings = t.strings.length;
    final bottomY = topPad + (nStrings - 1) * stringGap;

    // 1. Horizontal string lines & string labels (thinnest on top, thickest on bottom).
    for (var s = 0; s < nStrings; s++) {
      final y = topPad + s * stringGap;
      final thickness = 0.75 + s * 0.22;
      canvas.drawLine(
        Offset(leftMargin - 4, y),
        Offset(size.width - 10, y),
        Paint()
          ..strokeWidth = thickness
          ..color = kInk.withValues(alpha: 0.34),
      );
      final lbl = TextPainter(
        text: TextSpan(
          text: t.labels[s],
          style: TextStyle(
            fontFamily: 'TabMono',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: kInkSoft,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lbl.paint(canvas, Offset(12 - lbl.width / 2, y - lbl.height / 2));
    }

    // 2. Barlines, measure numbers, and subtle beat ticks.
    final barDur = tab.barDuration;
    final beatDur = barDur / tab.beatsPerBar;
    final bars = tab.barCount;
    final barPaint = Paint()
      ..strokeWidth = 1.1
      ..color = kInk.withValues(alpha: 0.42);
    final beatPaint = Paint()
      ..strokeWidth = 0.6
      ..color = kRule;

    for (var b = 0; b <= bars; b++) {
      final bx = leftMargin + b * barDur * pxPerSec;
      if (bx > size.width - 8) break;
      canvas.drawLine(Offset(bx, topPad), Offset(bx, bottomY), barPaint);
      if (b < bars) {
        final mLbl = TextPainter(
          text: TextSpan(
            text: 'M${b + 1}',
            style: TextStyle(fontFamily: 'TabMono', fontSize: 9.5, color: kInkSoft),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        mLbl.paint(canvas, Offset(bx + 3, 4));
        for (var bt = 1; bt < tab.beatsPerBar; bt++) {
          final tx = bx + bt * beatDur * pxPerSec;
          if (tx < size.width - 10) {
            canvas.drawLine(Offset(tx, bottomY + 3), Offset(tx, bottomY + 8), beatPaint);
          }
        }
      }
    }

    // 3. Notes, legato connectors, and active/selected highlights.
    final pos = clock.position;
    final pillBg = Paint()..color = kPaper;
    final activeBg = Paint()..color = kAccent;
    final selStroke = Paint()
      ..color = kAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    final legatoPaint = Paint()
      ..color = kAccent.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;

    for (var i = 0; i < tab.notes.length; i++) {
      final n = tab.notes[i];
      final x = leftMargin + n.start * pxPerSec;
      final y = topPad + n.stringIndex * stringGap;
      final isActive = pos >= n.start - 0.02 && pos <= n.start + math.max(0.14, n.dur);
      final isSelected = selectedIndex == i;

      // Legato arc / slide line from previous note on the same string.
      if (n.technique != TabTechnique.none && i > 0) {
        final prev = tab.notes[i - 1];
        if (prev.stringIndex == n.stringIndex) {
          final px = leftMargin + prev.start * pxPerSec;
          final midX = (px + x) * 0.5;
          if (n.technique == TabTechnique.slideUp || n.technique == TabTechnique.slideDown) {
            canvas.drawLine(
              Offset(px + 9, y + (n.technique == TabTechnique.slideUp ? 3 : -3)),
              Offset(x - 9, y + (n.technique == TabTechnique.slideUp ? -3 : 3)),
              legatoPaint,
            );
          } else {
            final arc = Path()
              ..moveTo(px + 6, y - 9)
              ..quadraticBezierTo(midX, y - 18, x - 6, y - 9);
            canvas.drawPath(arc, legatoPaint);
            final sym = n.technique == TabTechnique.hammerOn ? 'h' : 'p';
            final stp = TextPainter(
              text: TextSpan(
                text: sym,
                style: TextStyle(
                  fontFamily: 'TabMono',
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  color: kAccent,
                ),
              ),
              textDirection: TextDirection.ltr,
            )..layout();
            stp.paint(canvas, Offset(midX - stp.width / 2, y - 22));
          }
        }
      }

      // Subtle sustain tail bar.
      final tailW = math.min(n.dur * pxPerSec - 10, 48.0);
      if (tailW > 8) {
        canvas.drawLine(
          Offset(x + 9, y),
          Offset(x + 9 + tailW, y),
          Paint()
            ..strokeWidth = 2.0
            ..color = (isActive ? kAccent : kInk).withValues(alpha: isActive ? 0.45 : 0.14),
        );
      }

      final fretStr = '${n.fret}';
      final tp = TextPainter(
        text: TextSpan(
          text: fretStr,
          style: TextStyle(
            fontFamily: 'TabMono',
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: isActive ? kPaper : kInk,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final pillW = math.max(18.0, tp.width + 8.0);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y), width: pillW, height: 18),
        const Radius.circular(4),
      );
      canvas.drawRRect(rect, isActive ? activeBg : pillBg);
      if (isSelected && !isActive) {
        canvas.drawRRect(rect, selStroke);
      } else if (!isActive) {
        canvas.drawRRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7
            ..color = kRule,
        );
      }
      tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height / 2));
    }

    // 4. Live red-pencil playhead.
    final playX = leftMargin + pos * pxPerSec;
    if (playX >= leftMargin && playX <= size.width - 4) {
      canvas.drawLine(
        Offset(playX, topPad - 10),
        Offset(playX, bottomY + 12),
        Paint()
          ..strokeWidth = 2.0
          ..color = kAccent.withValues(alpha: 0.9),
      );
      canvas.drawCircle(Offset(playX, topPad - 11), 3.5, Paint()..color = kAccent);
    }
  }

  @override
  bool shouldRepaint(covariant _AudioTabCanvasPainter old) =>
      old.tab != tab || old.pxPerSec != pxPerSec || old.selectedIndex != selectedIndex;
}

/// Compact live fretboard strip synchronized directly to `_TabClock`, lighting up the exact
/// string(s) and fret(s) sounding right now (or currently selected by the user).
class _LiveNeckStripPainter extends CustomPainter {
  _LiveNeckStripPainter({
    required this.tuning,
    required this.clock,
    required this.fallbackNotes,
    required this.capo,
  }) : super(repaint: clock);

  final tablib.Tuning tuning;
  final _TabClock clock;
  final List<AudioTabNote> fallbackNotes;
  final int capo;

  static const _noteNames = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];

  @override
  void paint(Canvas canvas, Size size) {
    final nStrings = tuning.strings.length;
    const leftPad = 24.0;
    const topPad = 10.0;
    const bottomPad = 18.0;
    const frets = 12;
    final neckW = math.max(1.0, size.width - leftPad - 8);
    final neckH = math.max(1.0, size.height - topPad - bottomPad);
    final step = neckW / (frets + 1);
    final gap = nStrings > 1 ? neckH / (nStrings - 1) : neckH;

    final wire = Paint()
      ..strokeWidth = 0.7
      ..color = kInk.withValues(alpha: 0.30);
    final nut = Paint()
      ..strokeWidth = 2.4
      ..color = kInk.withValues(alpha: 0.80);

    for (var s = 0; s < nStrings; s++) {
      final y = topPad + s * gap;
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + neckW, y), wire);
      final sl = TextPainter(
        text: TextSpan(
          text: tuning.labels[s],
          style: TextStyle(fontFamily: 'TabMono', fontSize: 9.5, color: kInkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      sl.paint(canvas, Offset(10 - sl.width / 2, y - sl.height / 2));
    }

    for (var col = 1; col <= frets + 1; col++) {
      final x = leftPad + col * step;
      canvas.drawLine(
        Offset(x, topPad),
        Offset(x, topPad + neckH),
        col == 1 ? nut : wire,
      );
    }

    // Position inlay dots at 3, 5, 7, 9, 12.
    final inlay = Paint()..color = kInk.withValues(alpha: 0.16);
    for (final f in const [3, 5, 7, 9, 12]) {
      final cx = leftPad + (f + 0.5) * step;
      if (f == 12) {
        canvas.drawCircle(Offset(cx, topPad + neckH * 0.3), 2.8, inlay);
        canvas.drawCircle(Offset(cx, topPad + neckH * 0.7), 2.8, inlay);
      } else {
        canvas.drawCircle(Offset(cx, topPad + neckH * 0.5), 2.8, inlay);
      }
    }

    for (var f = 0; f <= frets; f++) {
      if (f > 0 && f != 3 && f != 5 && f != 7 && f != 9 && f != 12) continue;
      final fl = TextPainter(
        text: TextSpan(
          text: capo > 0 && f == 0 ? 'C$capo' : '$f',
          style: TextStyle(fontFamily: 'TabMono', fontSize: 8.5, color: kInkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      fl.paint(
        canvas,
        Offset(leftPad + (f + 0.5) * step - fl.width / 2, topPad + neckH + 4),
      );
    }

    final lit = clock.activeNotes.isNotEmpty ? clock.activeNotes : fallbackNotes;
    for (final n in lit) {
      if (n.stringIndex < 0 || n.stringIndex >= nStrings) continue;
      final f = n.fret.clamp(0, frets);
      final cx = leftPad + (f + 0.5) * step;
      final cy = topPad + n.stringIndex * gap;
      canvas.drawCircle(Offset(cx, cy), 8.5, Paint()..color = kAccent);
      final name = _noteNames[n.midi % 12];
      final tp = TextPainter(
        text: TextSpan(
          text: name,
          style: TextStyle(
            fontFamily: 'TabMono',
            fontSize: name.length > 1 ? 7.2 : 8.5,
            fontWeight: FontWeight.w700,
            color: kPaper,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _LiveNeckStripPainter old) =>
      old.tuning != tuning || old.fallbackNotes != fallbackNotes || old.capo != capo;
}
