part of '../song_screen.dart';

class _SeekPainter extends CustomPainter {
  _SeekPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..strokeWidth = 1.2
        ..color = kRule,
    );
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width * progress, y),
      Paint()
        ..strokeWidth = 1.6
        ..color = kInk.withValues(alpha: 0.75),
    );
    final x = size.width * progress;
    canvas.drawCircle(Offset(x, y), 3.2, Paint()..color = kAccent);
  }

  @override
  bool shouldRepaint(covariant _SeekPainter old) => old.progress != progress;
}

/// A chord diagram at the size a chord chart is read: a nut, four or five fret spaces, six
/// strings, a filled dot per fingered note, a ring for an open string and a cross for a muted one.
/// Low E on the left, thin e on the right.
void _drawNeck(
    Canvas canvas, Rect area, List<int?> shape, double reveal, bool isActive) {
  final fretted = [
    for (final f in shape)
      if (f != null && f > 0) f
  ];
  final top = fretted.isEmpty ? 0 : fretted.reduce(math.min);
  final bottom = fretted.isEmpty ? 3 : fretted.reduce(math.max);
  final fromFret = bottom <= 4 ? 0 : top - 1;
  final shown = (bottom - fromFret + 1).clamp(4, 5);
  final fh = area.height / shown;
  final dx = area.width / 5;
  final ink = kInk.withValues(alpha: 0.2 + (isActive ? 0.65 : 0.4) * reveal);
  final wire = ink.withValues(alpha: ink.a * 0.55);
  final dot =
      (isActive ? kAccent : kInk).withValues(alpha: 0.35 + 0.55 * reveal);

  canvas.drawLine(
    Offset(area.left - 1.5, area.top),
    Offset(area.right + 1.5, area.top),
    Paint()
      ..strokeWidth = 2.2
      ..color = ink
      ..strokeCap = StrokeCap.round,
  );
  for (var k = 1; k <= shown; k++) {
    final y = area.top + k * fh;
    canvas.drawLine(
        Offset(area.left, y),
        Offset(area.right, y),
        Paint()
          ..strokeWidth = 0.6
          ..color = wire);
  }
  for (var i = 0; i < 6; i++) {
    final x = area.right - i * dx; // thin e on the right, low E on the left
    canvas.drawLine(
        Offset(x, area.top),
        Offset(x, area.top + shown * fh),
        Paint()
          ..strokeWidth = 0.6
          ..color = wire);
  }

  final r = math.min(dx * 0.40, fh * 0.30);
  for (var i = 0; i < 6; i++) {
    final fret = shape[i];
    final x = area.right - i * dx;
    final markerY = area.top - fh * 0.42;
    if (fret == null) {
      final c = r * 0.8;
      final p = Paint()
        ..strokeWidth = 1.0
        ..color = ink;
      canvas.drawLine(
          Offset(x - c, markerY - c), Offset(x + c, markerY + c), p);
      canvas.drawLine(
          Offset(x + c, markerY - c), Offset(x - c, markerY + c), p);
      continue;
    }
    if (fret == 0) {
      canvas.drawCircle(
          Offset(x, markerY),
          r * 0.85,
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0);
      continue;
    }
    final y = area.top + (fret - fromFret - 0.5) * fh;
    canvas.drawCircle(Offset(x, y), r, Paint()..color = dot);
  }
}

/// The shape of the chord under the playhead, in one panel above the transport. This is the thing a
/// player looks at while playing, so it gets the room that per-bar diagrams used to spend.
class _NeckPanel extends StatelessWidget {
  const _NeckPanel(
      {required this.chord, required this.capo, required this.sounding});

  final String chord;
  final int capo;
  final String sounding;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: kRule, width: 1)),
      ),
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(chord,
                    style: TextStyle(
                        fontFamily: 'Amiri',
                        fontWeight: FontWeight.w700,
                        fontSize: 30,
                        color: kInk)),
                const SizedBox(height: 2),
                Text(
                  capo > 0
                      ? s.sheetCapoShapeSounding(sounding)
                      : s.sheetChordUnderCursor,
                  style: TextStyle(
                      fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          SizedBox(
            width: 78,
            height: 104,
            child: CustomPaint(painter: _NeckPanelPainter(chord)),
          ),
        ],
      ),
    );
  }
}

class _NeckPanelPainter extends CustomPainter {
  _NeckPanelPainter(this.chord);
  final String chord;

  @override
  void paint(Canvas canvas, Size size) {
    final h = math.min(size.height - 18, 84.0);
    final w = math.min(size.width - 4, h / 1.32);
    final rect = Rect.fromLTWH((size.width - w) / 2, 16, w, h);
    _drawNeck(canvas, rect, voicingFor(chord), 1.0, true);
  }

  @override
  bool shouldRepaint(covariant _NeckPanelPainter old) => old.chord != chord;
}
