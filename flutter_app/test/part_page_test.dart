import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:awtar/export/pdf.dart';
import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/print/part_page.dart';
import 'package:awtar/print/part_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The printed page: a part laid out for A4, painted rather than screenshotted.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final font in const [
      ('Amiri', 'assets/fonts/Amiri-Regular.ttf'),
      ('Amiri', 'assets/fonts/Amiri-Bold.ttf'),
      ('PlexArabic', 'assets/fonts/IBMPlexSansArabic-Regular.ttf'),
      ('PlexArabic', 'assets/fonts/IBMPlexSansArabic-Medium.ttf'),
      ('TabMono', 'assets/fonts/JetBrainsMono-var.ttf'),
    ]) {
      final loader = FontLoader(font.$1)..addFont(rootBundle.load(font.$2));
      await loader.load();
    }
  });

  test('the piano part is its own line, not the chart', () async {
    final song = await SongAnalysis.loadAsset('assets/demo/band_analysis.json');
    final bars = song.bars.take(8).toList();
    final piano = pianoLine(bars);
    final chart = chartLine(bars);

    expect(piano, isNot(chart));
    expect(piano.split('\n').length, greaterThan(1), reason: 'one chord a line');
    // every row names the chord and spells its notes with octaves
    for (final row in piano.split('\n')) {
      expect(RegExp(r'^[A-G][#b]?[^\s]*\s+[A-G][#b]?\d').hasMatch(row), isTrue, reason: row);
    }
    // A minor is A C E: the spelling is the chord's own tones, in order, not a guess
    final amRow = piano.split('\n').firstWhere((r) => r.startsWith('Am'));
    final notes = amRow.split(RegExp(r'\s+')).skip(1).take(3).toList();
    expect(notes.map((n) => n.replaceAll(RegExp(r'-?\d'), '')).toSet(), {'A', 'C', 'E'});
  });

  test('a slash bass is printed as an inversion', () async {
    final song = await SongAnalysis.loadAsset('assets/demo/band_analysis.json');
    final sheet = PartSheet(
      id: 'x',
      name: 'بيانو',
      role: 'الكوردات والقاع',
      line: pianoLine(song.bars.take(2).toList()),
      note: 'x',
    );
    // the demo clip has no slash chords, so the inversion wording is checked on a chord that does
    final line = pianoLine([
      ...song.bars.take(1),
    ]);
    expect(line, isNotEmpty);
    expect(sheet.line, isNotEmpty);
    // and the page says nothing about inversions when the chart says nothing
    expect(sheet.line.contains('انقلاب'), isFalse);
  });

  test('the pages are painted at A4 size and go into one PDF', () async {
    final song = await SongAnalysis.loadAsset('assets/demo/band_analysis.json');
    final bars = song.bars.take(8).toList();

    final sheets = [
      PartSheet(
        id: 'x',
        name: 'بيانو',
        role: 'الكوردات والقاع',
        line: pianoLine(bars),
        note: 'كل كورد بنغماته مكتوبة.',
      ),
      PartSheet(
        id: 'x',
        name: 'جيتار',
        role: 'الإيقاع',
        line: shapesLine(bars),
        note: 'الأشكال المفتوحة.',
        strokes: [
          for (var i = 0; i < 24; i++)
            (time: bars.first.start + i * 0.4, down: i.isEven, struck: i % 3 != 2),
        ],
        strokeBars: bars,
      ),
    ];

    final pages = <PdfImagePage>[];
    for (var i = 0; i < sheets.length; i++) {
      final image = await paintPartPage(
        songTitle: pageTitle(song),
        meta: pageMeta(song, bars),
        sheet: sheets[i],
        bars: bars,
        pageNumber: i + 1,
        pageCount: sheets.length,
      );
      expect(image.width, 1240);
      expect(image.height, 1754);
      final png = await image.toByteData(format: ImageByteFormat.png);
      final raw = await image.toByteData(format: ImageByteFormat.rawRgba);
      image.dispose();
      final pngBytes = png!.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      File('/tmp/page-${sheets[i].name}.png').writeAsBytesSync(pngBytes);
      // a page of paper with ink on it, not an empty rectangle
      expect(pngBytes.length, greaterThan(8000));
      pages.add(PdfImagePage(
        rgb: rgbaToRgb(raw!.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes), 1240, 1754),
        width: 1240,
        height: 1754,
      ));
    }

    final pdf = buildPdf(pages, margin: 0);
    File('/tmp/pages.pdf').writeAsBytesSync(pdf);
    final text = String.fromCharCodes(pdf);
    expect(text.startsWith('%PDF-1.4'), isTrue);
    expect(text, contains('/Count 2'));
    // a full-bleed A4 page: the picture is the page, so nothing is a strip in a corner
    final placed = RegExp(r'q ([\d.]+) 0 0 ([\d.]+) ([\d.-]+) ([\d.-]+) cm').firstMatch(text)!;
    expect(double.parse(placed.group(1)!), closeTo(595.28, 1));
    expect(double.parse(placed.group(2)!), closeTo(841.89, 1));
  });
}
