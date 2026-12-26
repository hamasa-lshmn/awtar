import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models/song_analysis.dart';
import '../theme/palette.dart' show Palette;
import 'part_sheet.dart';

/// A part laid out for a piece of paper, painted straight onto a canvas.
///
/// Not a screenshot of the screen: the page is composed for A4, with the song's name, its key and
/// tempo, the part, the honesty line under it, and a footer that says the whole thing is a
/// suggestion. It is painted rather than captured so the picture is the page and nothing else, and
/// so it does not matter which card happens to be on screen.
const double kPageWidth = 1240; // A4 at 150 dpi
const double kPageHeight = 1754;

Future<ui.Image> paintPartPage({
  required String songTitle,
  required String meta,
  required PartSheet sheet,
  List<Bar> bars = const [],
  int pageNumber = 1,
  int pageCount = 1,
  Strings s = const StringsAr(),
  double width = kPageWidth,
  double height = kPageHeight,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width, height));
  const margin = 96.0;
  final content = width - margin * 2;

  canvas.drawRect(Rect.fromLTWH(0, 0, width, height), Paint()..color = Palette.lightPaper);

  TextPainter text(
    String value, {
    required double size,
    required String family,
    Color color = Palette.lightInk,
    FontWeight weight = FontWeight.w400,
    double lineHeight = 1.5,
    TextDirection direction = TextDirection.rtl,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
            fontFamily: family, fontSize: size, color: color, fontWeight: weight, height: lineHeight),
      ),
      textDirection: direction,
      textAlign: direction == TextDirection.rtl ? TextAlign.right : TextAlign.left,
    )..layout(maxWidth: content);
    return painter;
  }

  void draw(TextPainter painter, double y) => painter.paint(canvas, Offset(margin, y));

  var y = margin;

  draw(text(s.printHeader, size: 26, family: 'PlexArabic', color: Palette.lightInkSoft), y);
  y += 42;

  draw(text(songTitle, size: 62, family: 'Amiri', weight: FontWeight.w700, lineHeight: 1.2), y);
  y += 92;

  draw(text(meta, size: 29, family: 'PlexArabic', color: Palette.lightInkSoft), y);
  y += 52;

  canvas.drawLine(
    Offset(margin, y),
    Offset(width - margin, y),
    Paint()
      ..color = Palette.lightRule
      ..strokeWidth = 1.6,
  );
  y += 56;

  // the body: the part, its line, the strumming hand, and the sentence under it. Measured first,
  // then placed so the page is composed rather than filled from the top down.
  final name = text(sheet.chartOnly ? s.printChart : sheet.name,
      size: 52, family: 'Amiri', weight: FontWeight.w700, lineHeight: 1.2);
  final role = text(sheet.chartOnly ? s.printNotAPart : sheet.role,
      size: 27, family: 'PlexArabic', color: Palette.lightAccent, lineHeight: 1.2);

  final isArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(sheet.line);
  final line = text(
    sheet.line,
    size: isArabic ? 34 : 52,
    family: isArabic ? 'PlexArabic' : 'Amiri',
    weight: FontWeight.w700,
    lineHeight: 1.85,
    direction: isArabic ? TextDirection.rtl : TextDirection.ltr,
  );
  final note = text(sheet.note, size: 28, family: 'PlexArabic', color: Palette.lightInkSoft, lineHeight: 1.8);
  final strokes = sheet.strokes.isNotEmpty && !sheet.chartOnly;

  const strokeStrip = 108.0;
  final bodyHeight = name.height + 26 + line.height + (strokes ? strokeStrip + 26 : 0) + 44 + note.height;
  final footer = text(s.printFooter,
      size: 24, family: 'PlexArabic', color: Palette.lightInkSoft);
  final footerTop = height - margin - footer.height - 24;
  // the part sits under the header, the chart sits above the footer, and the air is between them
  var body = y + 56;

  name.paint(canvas, Offset(margin, body));
  body += name.height - 6;
  role.paint(canvas, Offset(margin, body));
  body += role.height + 22;

  line.paint(canvas, Offset(margin, body));
  body += line.height;

  if (strokes) {
    body = _paintStrokes(canvas, sheet, margin, body + 26, content) + 44;
  } else {
    body += 44;
  }

  note.paint(canvas, Offset(margin, body));

  final chartHeight = chartHeightFor(bars);
  if (chartHeight > 0) {
    _paintChart(canvas, bars, margin, footerTop - 36 - chartHeight, content);
  }

  footer.paint(canvas, Offset(margin, footerTop + 24));
  if (pageCount > 1) {
    final number = TextPainter(
      text: TextSpan(
        text: '$pageNumber / $pageCount',
        style: TextStyle(fontFamily: 'TabMono', fontSize: 22, color: Palette.lightInkSoft),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: content);
    number.paint(canvas, Offset(margin, footerTop + 24));
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(width.round(), height.round());
  picture.dispose();
  return image;
}

/// How tall the chart block will be, so it can be placed against the footer instead of running
/// under it.
double chartHeightFor(List<Bar> bars, {int perRow = 4, double rowHeight = 128, double gap = 12}) {
  if (bars.isEmpty) return 0;
  final rows = (bars.length + perRow - 1) ~/ perRow;
  return rows * rowHeight + (rows - 1) * gap;
}

/// The chart the part came from, four bars a line, so the page carries both the part and the bars
/// it was read from instead of one short line of type and three quarters of empty paper.
double _paintChart(Canvas canvas, List<Bar> bars, double left, double top, double width) {
  if (bars.isEmpty) return top;
  const perRow = 4;
  const rowHeight = 128.0;
  const gap = 12.0;
  final boxWidth = (width - gap * (perRow - 1)) / perRow;
  final rule = Paint()
    ..color = Palette.lightRule
    ..strokeWidth = 1.2
    ..style = PaintingStyle.stroke;

  var y = top;
  for (var i = 0; i < bars.length; i += perRow) {
    final row = bars.sublist(i, (i + perRow).clamp(0, bars.length));
    for (var j = 0; j < row.length; j++) {
      // time runs left to right, whatever the language of the page
      final x = left + j * (boxWidth + gap);
      canvas.drawRect(Rect.fromLTWH(x, y, boxWidth, rowHeight), rule);
      final bar = row[j];
      final number = TextPainter(
        text: TextSpan(
          text: '${bars.indexOf(bar) + 1}',
          style: TextStyle(fontFamily: 'TabMono', fontSize: 18, color: Palette.lightInkSoft),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: boxWidth - 16);
      number.paint(canvas, Offset(x + 8, y + 8));

      final chords = <String>[];
      for (final part in bar.parts) {
        if (chords.isEmpty || chords.last != part.chord) chords.add(part.chord);
      }
      final symbol = TextPainter(
        text: TextSpan(
          text: chords.join(' '),
          style: TextStyle(
              fontFamily: 'Amiri', fontSize: 40, fontWeight: FontWeight.w700, color: Palette.lightInk),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: boxWidth - 16);
      symbol.paint(canvas, Offset(x + 8, y + 44));
    }
    y += rowHeight + gap;
  }
  return y;
}

/// The strumming hand over the bars, drawn for the page: a down or up arrow on every beat the
/// analysis heard a stroke on, a dot where the beat passed without one.
double _paintStrokes(Canvas canvas, PartSheet sheet, double left, double top, double width) {
  final bars = sheet.strokeBars;
  if (bars.isEmpty) return top;
  const stripHeight = 96.0;
  final start = bars.first.start;
  final span = bars.last.end - start;
  if (span <= 0) return top;

  final ink = Paint()
    ..color = Palette.lightInk
    ..strokeWidth = 2.6
    ..strokeCap = StrokeCap.round;
  final faint = Paint()..color = Palette.lightInkSoft;

  // bar lines, so the hand can see where the bar turns
  final rule = Paint()
    ..color = Palette.lightRule
    ..strokeWidth = 1.2;
  for (final bar in bars) {
    final x = left + width - (bar.start - start) / span * width;
    canvas.drawLine(Offset(x, top), Offset(x, top + stripHeight), rule);
  }

  for (final stroke in sheet.strokes) {
    final x = left + width - (stroke.time - start) / span * width;
    final mid = top + stripHeight / 2;
    if (!stroke.struck) {
      canvas.drawCircle(Offset(x, mid), 2.4, faint);
      continue;
    }
    if (stroke.down) {
      canvas.drawLine(Offset(x, mid - 20), Offset(x, mid + 20), ink);
      canvas.drawLine(Offset(x, mid + 20), Offset(x - 7, mid + 9), ink);
      canvas.drawLine(Offset(x, mid + 20), Offset(x + 7, mid + 9), ink);
    } else {
      canvas.drawLine(Offset(x, mid + 20), Offset(x, mid - 20), ink);
      canvas.drawLine(Offset(x, mid - 20), Offset(x - 7, mid - 9), ink);
      canvas.drawLine(Offset(x, mid - 20), Offset(x + 7, mid - 9), ink);
    }
  }
  return top + stripHeight;
}

/// The song title as a page header: the file's own name, without its extension or the analyser's
/// numbering, so the page does not print "demo_analysis".
String pageTitle(SongAnalysis song, [Strings s = const StringsAr()]) {
  final title = song.title.trim();
  if (title.isEmpty) return s.printNoName;
  return title;
}

/// Key, tempo and the bars this page covers, in one line under the title.
String pageMeta(SongAnalysis song, List<Bar> bars, [Strings s = const StringsAr()]) {
  final from = bars.isEmpty ? 0 : song.bars.indexOf(bars.first) + 1;
  final to = bars.isEmpty ? 0 : from + bars.length - 1;
  return s.printMeta(song.key, song.bpm.round(), from, to, song.bars.length);
}
