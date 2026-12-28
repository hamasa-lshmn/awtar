part of '../song_screen.dart';

class SheetPainter extends CustomPainter {
  SheetPainter({
    required this.song,
    required this.tappedBar,
    required this.page,
    this.capo = 0,
    required this.clock,
    required this.revealAnim,
    required this.landingAnim,
    this.reduceMotion = false,
    required this.playing,
    this.tab,
    this.loopFrom,
    this.loopTo,
    this.corrected = const <String>{},
  }) : super(repaint: Listenable.merge([clock, revealAnim, landingAnim]));

  final SongAnalysis song;
  final int tappedBar;

  /// Which page of bars this painter draws. A page is [_barsPerPage] bars, which is what fits
  /// readably on a phone; a 157-bar song is 40 pages, not one wall of slivers.
  final int page;
  final int capo;
  final _PlaybackClock clock;
  final Animation<double> revealAnim;
  final Animation<double> landingAnim;
  final bool reduceMotion;
  final bool playing;

  double get position => clock.position;
  double get beatPhase => clock.beatPhase;
  bool get isDownbeat => clock.isDownbeat;
  double get reveal =>
      reduceMotion ? 1.0 : Curves.easeOutCubic.transform(revealAnim.value);
  double get landing =>
      reduceMotion ? 1.0 : Curves.easeOutBack.transform(landingAnim.value);

  /// Tab read from the audio, drawn on the same bar grid as the chords. Null on a strummed song.
  final MelodyTab? tab;

  /// The bars practice loops over, when practice is on. The range is drawn on the music, so it is
  /// read off the sheet and not off a label in the footer.
  final int? loopFrom;
  final int? loopTo;

  /// 'bar:part' for every chord the player changed by hand, so the sheet can say which chords are
  /// his and not the analysis'.
  final Set<String> corrected;

  /// Bars on a page. Four when the music is one chord to a bar, three when a bar has to hold four
  /// chords: the type stays the same size and the page holds fewer bars, rather than the other way
  /// round.
  /// How wide the sheet has to be for every bar to keep a readable minimum width.
  ///
  /// A bar's parts are laid out inside its own cell, each at least as wide as its chord name. When
  /// a bar holds three chords that minimum is wider than an equal share of the screen, so the cell
  /// used to spill past the right edge — the last bar of a row lost its chord and its mark. The
  /// sheet is laid out at this width instead, and the row scrolls when it is wider than the screen.
  static double contentWidth(double available, SongAnalysis song, int capo,
      {bool withTab = false}) {
    final perRow = perRowFor(song, available, capo);
    const left = _SheetMetrics.left;
    final screenSlot = (available - left * 2) / perRow;
    // the sheet shrinks its own type until the widest bar fits its cell, so in the ordinary case
    // the sheet is exactly the screen and nothing is cut at either edge
    final widest = widestNeed(song, capo, 11);
    if (widest <= screenSlot - 6) return available;
    // only a bar that cannot be read at the smallest type makes the row wider than the phone
    final exact = left * 2 + widest * perRow;
    return exact + 6;
  }

  /// How many bars a row holds at this width: the usual count, cut down until the widest bar fits
  /// its cell at the smallest readable type. A dense bar gets a wider cell instead of a clipped one.
  static int perRowFor(SongAnalysis song, double width, int capo) {
    var n = barsPerPageFor(song);
    final need = widestNeed(song, capo, 11);
    while (n > 1 && need > (width - _SheetMetrics.left * 2) / n - 6) {
      n--;
    }
    return n;
  }

  static int barsPerPageFor(SongAnalysis song) {
    var most = 1;
    for (final b in song.bars) {
      final n = b.parts.length;
      if (n > most) most = n;
    }
    return most >= 4 ? 3 : 4;
  }

  /// Which chord of which bar sits under a tap: the bar comes from the same grid the painter uses,
  /// then the segment inside the bar from where along the slot the finger landed.
  static (int bar, int part)? chordAt(Offset p, Size size, SongAnalysis song, int page,
      {bool withTab = false, int capo = 0}) {
    final bar = barIndexAt(p, size, song, page, withTab: withTab, capo: capo);
    if (bar < 0 || bar >= song.bars.length) return null;
    final m = _SheetMetrics.of(size.width, size.height, song, withTab: withTab, capo: capo);
    const left = _SheetMetrics.left;
    final row = (p.dy / m.rowH).floor();
    final pageStart = page * m.perRow * m.rows;
    final local = bar - pageStart;
    if (local < 0) return null;
    final col = local % m.perRow;
    if (row != local ~/ m.perRow) return null;
    final x0 = left + col * m.slotW;
    final bars = song.bars[bar];
    final span = math.max(0.05, bars.end - bars.start);
    final f = ((p.dx - x0) / m.slotW).clamp(0.0, 1.0);
    final parts = bars.parts;
    for (var i = 0; i < parts.length; i++) {
      final f0 = ((parts[i].start - bars.start) / span).clamp(0.0, 1.0);
      final f1 = ((parts[i].end - bars.start) / span).clamp(0.0, 1.0);
      if (f >= f0 - 0.02 && f < f1 + 0.02) return (bar, i);
    }
    return (bar, 0);
  }

  /// Actual number of bars rendered on one page at [size] (`perRow * rows`).
  static int barsPerPageAt(SongAnalysis song, Size size,
      {bool withTab = false, int capo = 0}) {
    final m = _SheetMetrics.of(size.width, size.height, song,
        withTab: withTab, capo: capo);
    return math.max(1, m.perRow * m.rows);
  }

  /// How many pages the song needs at this size: systems of bars, not one wall of slivers.
  static int pageCount(SongAnalysis song, Size size,
      {bool withTab = false, int capo = 0}) {
    final perPage = barsPerPageAt(song, size, withTab: withTab, capo: capo);
    return (song.bars.length / perPage).ceil().clamp(1, 9999);
  }

  /// Which bar sits under a tap on this page.
  static int barIndexAt(Offset p, Size size, SongAnalysis song, int page,
      {bool withTab = false, int capo = 0}) {
    final m = _SheetMetrics.of(size.width, size.height, song, withTab: withTab, capo: capo);
    const left = _SheetMetrics.left;
    final right = size.width - left;
    if (p.dx < left || p.dx > right) return -1;
    final row = (p.dy / m.rowH).floor();
    if (row < 0 || row >= m.rows) return -1;
    final col = ((p.dx - left) / m.slotW).floor().clamp(0, m.perRow - 1);
    final idx = page * m.perRow * m.rows + row * m.perRow + col;
    return idx < song.bars.length ? idx : -1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // the beat moves the page itself, not one element: fast attack, quick settle,
    // stronger on the downbeat
    if (playing) {
      final lift =
          math.pow(1 - beatPhase, 3).toDouble() * (isDownbeat ? 3.4 : 1.6);
      canvas.translate(0, -lift);
    }

    final m = _SheetMetrics.of(size.width, size.height, song, withTab: tab != null, capo: capo);
    final pageStart = page * m.perRow * m.rows;
    if (pageStart >= song.bars.length) return;

    for (var r = 0; r < m.rows; r++) {
      final rowStart = pageStart + r * m.perRow;
      if (rowStart >= song.bars.length) break;
      final rowEnd = math.min(rowStart + m.perRow, song.bars.length);
      canvas.save();
      canvas.translate(0, r * m.rowH);
      _paintRow(
          canvas, song.bars.sublist(rowStart, rowEnd), rowStart, m, size.width);
      canvas.restore();
    }
    _paintLoop(canvas, m, size, pageStart);
  }

  /// The practice loop on the music: a wash under the bars in the range and a bracket along their
  /// foot, so the eye sees where the loop starts and ends without reading a number.
  void _paintLoop(Canvas canvas, _SheetMetrics m, Size size, int pageStart) {
    final from = loopFrom;
    final to = loopTo;
    if (from == null || to == null || to < from) return;
    const left = _SheetMetrics.left;
    final wash = Paint()..color = kAccent.withValues(alpha: 0.07);
    final foot = Paint()
      ..color = kAccent
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (var i = from; i <= to; i++) {
      if (i < pageStart || i >= pageStart + m.perRow * m.rows) continue;
      final local = i - pageStart;
      final row = local ~/ m.perRow;
      final col = local % m.perRow;
      final x = left + col * m.slotW;
      final y = row * m.rowH;
      canvas.drawRect(Rect.fromLTWH(x + 2, y + 4, m.slotW - 4, m.rowH - 14), wash);
      canvas.drawLine(Offset(x + 5, y + m.rowH - 9), Offset(x + m.slotW - 5, y + m.rowH - 9), foot);
    }
  }

  /// Adjacent parts that name the same chord, joined into one.
  static List<BarChord> _sameChordMerged(List<BarChord> parts) {
    if (parts.length < 2) return parts;
    final out = <BarChord>[];
    for (final p in parts) {
      if (out.isNotEmpty && out.last.chord == p.chord) {
        out[out.length - 1] = BarChord(
            start: out.last.start, end: p.end, chord: p.chord, confidence: p.confidence);
      } else {
        out.add(p);
      }
    }
    return out;
  }

  /// One system: bar numbers, the bar's chords at the sheet's one type size, the hairline between
  /// two chords of a bar, the beat marks and the rule.

  void _confidenceMark(Canvas canvas, Offset at, double width,
      ConfidenceBand band, double reveal) {
    final p = Paint()
      ..color = kInk.withValues(alpha: 0.55 * reveal)
      ..strokeWidth = 1.2;
    switch (band) {
      case ConfidenceBand.sure:
        canvas.drawLine(at, Offset(at.dx + width, at.dy), p);
      case ConfidenceBand.unsure:
        for (var x = 0.0; x < width; x += 5) {
          canvas.drawLine(Offset(at.dx + x, at.dy),
              Offset(at.dx + math.min(x + 2.8, width), at.dy), p);
        }
      case ConfidenceBand.guessing:
        for (var x = 1.0; x < width; x += 5) {
          canvas.drawCircle(Offset(at.dx + x, at.dy), 1.0,
              Paint()..color = kInk.withValues(alpha: 0.55 * reveal));
        }
    }
  }

  void _pencilCircle(Canvas canvas, Rect r) {
    final path = Path();
    const steps = 36;
    final cx = r.center.dx;
    final cy = r.center.dy;
    for (var i = 0; i <= steps; i++) {
      final a = (i / steps) * math.pi * 2;
      final wobble = 1 + 0.045 * math.sin(a * 3 + 1.2) + 0.02 * math.sin(a * 7);
      final x = cx + math.cos(a) * (r.width / 2 + 3) * wobble;
      final y = cy + math.sin(a) * (r.height / 2 + 3) * wobble;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = kAccent.withValues(alpha: 0.75),
    );
  }

  @override
  bool shouldRepaint(covariant SheetPainter old) =>
      old.song != song ||
      old.page != page ||
      old.playing != playing ||
      old.tappedBar != tappedBar ||
      old.capo != capo ||
      old.loopFrom != loopFrom ||
      old.loopTo != loopTo ||
      old.tab != tab ||
      old.corrected != corrected ||
      old.clock != clock ||
      old.reduceMotion != reduceMotion;

  /// The largest type size at which the widest chord name fits a slot [maxWidth] wide.
  /// How wide the widest bar is at [size]: every chord shape in it, plus the gap between them.
  static final Map<int, double> _widestCache = <int, double>{};

  static double widestNeed(SongAnalysis song, int capo, double size) {
    final key = Object.hash(
      identityHashCode(song),
      song.bars.length,
      song.key,
      capo,
      (size * 2).round(),
    );
    final hit = _widestCache[key];
    if (hit != null) return hit;

    var widest = 0.0;
    for (final b in song.bars) {
      var need = 0.0;
      for (final part in b.parts) {
        final tp = TextPainter(
          text: TextSpan(
            text: shapeFor(part.chord, capo, key: song.key),
            style: TextStyle(
                fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: size),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        need += tp.width + 6;
      }
      if (need > widest) widest = need;
    }
    if (_widestCache.length > 96) _widestCache.clear();
    _widestCache[key] = widest;
    return widest;
  }

  static double fitChordSize(String widest, double maxWidth) {
    var size = 34.0;
    while (size > 11) {
      final tp = TextPainter(
        text: TextSpan(
            text: widest,
            style: TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: size)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (tp.width <= maxWidth) break;
      size -= 1;
    }
    return size;
  }

  /// A chord diagram, at the size a chord chart is actually read: a nut, four or five fret
  /// spaces, six strings, a dot on each fingered note, a ring for an open string and a cross for a
  /// muted one. The chord under the playhead is in pencil red; the others are in ink.
}
