part of '../song_screen.dart';

class _MicMark extends StatelessWidget {
  const _MicMark({required this.rms, required this.active});
  final double rms;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
            color: kInk.withValues(alpha: 0.25 + 0.55 * rms),
            width: 1 + rms * 1.4),
      ),
      child: Icon(Icons.mic_none,
          size: 13, color: kInk.withValues(alpha: 0.45 + 0.5 * rms)),
    );
  }
}

class _LegendMark extends StatelessWidget {
  const _LegendMark({required this.kind, required this.label});
  final int kind;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CustomPaint(size: const Size(18, 6), painter: _MarkPainter(kind)),
        const SizedBox(width: 4),
        Text(label,
            style: TextStyle(
                fontFamily: 'PlexArabic', fontSize: 9, color: kInkSoft)),
      ],
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.kind);
  final int kind;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = kInk
      ..strokeWidth = 1.2;
    final y = size.height / 2;
    switch (kind) {
      case 0:
        canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
      case 1:
        for (var x = 0.0; x < size.width; x += 5) {
          canvas.drawLine(Offset(x, y), Offset(x + 2.6, y), p);
        }
      default:
        for (var x = 1.0; x < size.width; x += 5) {
          canvas.drawCircle(Offset(x, y), 1, p..style = PaintingStyle.fill);
        }
    }
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.kind != kind;
}

/// One set of measurements for a sheet page, so the painter and the widget that sizes the page
/// agree: a chord line, its diagram directly under it, then the beat marks and the rule. The page
/// One set of measurements for a sheet page: how many bars to a system, how many systems on the
/// page, and one chord type size for the whole sheet. A system is a chord line with its beat marks
/// and rule; nothing else sits in it, so the page carries eight to twelve bars at once.
class _SheetMetrics {
  _SheetMetrics({
    required this.perRow,
    required this.rows,
    required this.slotW,
    required this.chordSize,
    required this.rowH,
  });

  final int perRow;
  final int rows;
  final double slotW;
  final double chordSize;
  final double rowH;

  static const double left = 22.0;
  static const double top = 4.0;
  static const double barNoH = 14.0;

  /// The height one system needs to stay readable.
  static const double rowContent = 96.0;

  /// Room the tab staff takes under the chord line, when there is one.
  static const double tabH = 46.0;

  static final Map<int, _SheetMetrics> _cache = <int, _SheetMetrics>{};

  static _SheetMetrics of(double width, double height, SongAnalysis song,
      {bool withTab = false, int capo = 0}) {
    final key = Object.hash(
      identityHashCode(song),
      song.bars.length,
      capo,
      withTab,
      width.round(),
      height.round(),
    );
    final hit = _cache[key];
    if (hit != null) return hit;

    final perRow = SheetPainter.perRowFor(song, width, capo);
    final slotW = (width - left * 2) / perRow;
    var mostParts = 1;
    for (final b in song.bars) {
      if (b.parts.length > mostParts) mostParts = b.parts.length;
    }
    // One type size for the whole sheet, set by the busiest bar: the largest size at which the
    // widest bar's own chord shapes fit their slot. Measuring 'maj7' alone let a bar of two long
    // shapes overflow its cell, which is what put the last bar's chord past the sheet's edge.
    var chordSize = math.min(34.0, SheetPainter.fitChordSize('maj7', slotW / mostParts - 10));
    while (chordSize > 11 && SheetPainter.widestNeed(song, capo, chordSize) > slotW - 6) {
      chordSize -= 0.5;
    }
    final wanted = (song.bars.length / perRow).ceil();
    final rowNeed = rowContent + (withTab ? tabH : 0.0);
    final fits = (height / rowNeed).floor().clamp(1, 4);
    final rows = math.max(1, math.min(wanted, fits));
    final rowH = math.min(height / rows, 122.0);
    final result = _SheetMetrics(
      perRow: perRow,
      rows: rows,
      slotW: slotW,
      chordSize: chordSize,
      rowH: rowH,
    );
    if (_cache.length > 24) _cache.clear();
    _cache[key] = result;
    return result;
  }
}

/// Pre-indexed per-song structures computed ONCE per song (not 60-120x/sec during playback):
/// - beats grouped by bar index in O(beats + bars) so `_paintRow` never scans all beats per row
/// - best capo suggestion cached once instead of running `suggestCapoFor` every frame
/// - bounded `TextPainter` layout cache for chord symbols and bar numbers
class _SongRenderCache {
  _SongRenderCache({
    required this.beatsByBar,
    required this.bestCapo,
  });

  final List<List<({int index, double time})>> beatsByBar;
  final CapoSuggestion? bestCapo;

  static final Map<int, _SongRenderCache> _bySong = <int, _SongRenderCache>{};
  static final Map<int, TextPainter> _textCache = <int, TextPainter>{};

  static _SongRenderCache of(SongAnalysis song) {
    final key = Object.hash(
      identityHashCode(song),
      song.bars.length,
      song.beats.length,
    );
    final hit = _bySong[key];
    if (hit != null) return hit;

    final barCount = song.bars.length;
    final beatsByBar = List<List<({int index, double time})>>.generate(
      barCount,
      (_) => <({int index, double time})>[],
    );
    var bIdx = 0;
    for (var i = 0; i < song.beats.length && barCount > 0; i++) {
      final t = song.beats[i];
      while (bIdx < barCount - 1 && t >= song.bars[bIdx].end) {
        bIdx++;
      }
      final bar = song.bars[bIdx];
      if (t >= bar.start && t < bar.end) {
        beatsByBar[bIdx].add((index: i, time: t));
      }
    }

    CapoSuggestion? bestCapo;
    if (barCount > 0) {
      bestCapo = suggestCapoFor([
        for (final b in song.bars)
          for (final p in b.parts) p.chord,
      ]);
    }

    final result = _SongRenderCache(
      beatsByBar: beatsByBar,
      bestCapo: bestCapo,
    );
    if (_bySong.length > 16) _bySong.clear();
    _bySong[key] = result;
    return result;
  }

  static TextPainter text({
    required String value,
    required String fontFamily,
    required double fontSize,
    required Color color,
    FontWeight fontWeight = FontWeight.w400,
  }) {
    final key = Object.hash(
      value,
      fontFamily,
      (fontSize * 4).round(),
      color.toARGB32(),
      fontWeight.value,
    );
    final hit = _textCache[key];
    if (hit != null) return hit;

    final tp = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: fontFamily,
          fontWeight: fontWeight,
          fontSize: fontSize,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    if (_textCache.length > 512) _textCache.clear();
    _textCache[key] = tp;
    return tp;
  }
}

/// The sheet: bar numbers, chord symbols in Amiri, a six-line tab staff carrying each chord's
/// voicing, confidence as the chord's underline (solid / dashed / dotted), the playhead in
/// pencil red, and a hand-drawn circle around the chord being played.
