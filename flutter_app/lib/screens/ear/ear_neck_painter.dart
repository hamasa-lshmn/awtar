part of '../ear_screen.dart';

class _NeckPainter extends CustomPainter {
  _NeckPainter({
    required this.q,
    required this.answered,
    required this.picked,
    this.tapString,
    this.tapFret,
  });

  final _Question q;
  final bool answered;
  final String? picked;

  /// Where he pressed: a ring on the spot, filled when it was right, so a tap is a thing he can
  /// see rather than a silence.
  final int? tapString;
  final int? tapFret;

  @override
  void paint(Canvas canvas, Size size) {
    const labelW = 18.0;
    const bottomPad = 16.0;
    final width = math.max(1.0, size.width - labelW);
    final step = width / 13; // col 0 = open string (0), cols 1..12 = frets 1..12
    final gap = math.max(1.0, size.height - bottomPad) / 5;

    final wire = Paint()
      ..strokeWidth = 0.7
      ..color = kInk.withValues(alpha: 0.35);
    final nut = Paint()
      ..strokeWidth = 2.4
      ..color = kInk.withValues(alpha: 0.8);

    for (var s = 0; s < 6; s++) {
      final y = s * gap;
      canvas.drawLine(Offset(0, y), Offset(width, y), wire);
      final label = TextPainter(
        text: TextSpan(
            text: _stringLabels[s],
            style: TextStyle(
                fontFamily: 'TabMono', fontSize: 9, color: kInkSoft)),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(width + 4, y - label.height / 2));
    }
    // Nut sits at col 1 (between open string col 0 and fret 1); fret wires at cols 2..13.
    for (var col = 1; col <= 13; col++) {
      final x = col * step;
      canvas.drawLine(Offset(x, 0), Offset(x, 5 * gap), col == 1 ? nut : wire);
    }
    for (var f = 0; f <= 12; f++) {
      final label = TextPainter(
        text: TextSpan(
            text: '$f',
            style: TextStyle(
                fontFamily: 'TabMono', fontSize: 8, color: kInkSoft)),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
          canvas, Offset((f + 0.5) * step - label.width / 2, 5 * gap + 3));
    }

    // the position dots a player steers by (inside fret cells 3, 5, 7, 9, 12)
    for (final f in const [3, 5, 7, 9, 12]) {
      final x = (f + 0.5) * step;
      if (f == 12) {
        canvas.drawCircle(Offset(x, gap * 1.6), 3,
            Paint()..color = kInk.withValues(alpha: 0.25));
        canvas.drawCircle(Offset(x, gap * 3.4), 3,
            Paint()..color = kInk.withValues(alpha: 0.25));
      } else {
        canvas.drawCircle(Offset(x, gap * 2.5), 3,
            Paint()..color = kInk.withValues(alpha: 0.25));
      }
    }

    final target = q.kind == _Kind.note ? q.midis.first : q.midis.last;
    final anchor = q.anchor;
    for (var s = 0; s < 6; s++) {
      for (var f = 0; f <= 12; f++) {
        final midi = _openStrings[s] + f;
        final x = (f + 0.5) * step;
        final y = s * gap;
        if (tapFret != null && tapString == s && f == tapFret) {
          canvas.drawCircle(
              Offset(x, y),
              6,
              Paint()
                ..color = kAccent
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2);
        }
        if (anchor != null && midi == anchor) {
          canvas.drawCircle(Offset(x, y), 5, Paint()..color = kAccent);
        } else if (answered &&
            (q.kind == _Kind.interval
                ? midi == target
                : midi % 12 == target % 12)) {
          canvas.drawCircle(
              Offset(x, y),
              4.5,
              Paint()
                ..color = kAccent.withValues(alpha: 0.35)
                ..style = PaintingStyle.fill);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NeckPainter old) =>
      old.answered != answered ||
      old.q != q ||
      old.picked != picked ||
      old.tapString != tapString ||
      old.tapFret != tapFret;
}
