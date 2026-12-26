// Four parts must make four different pages, each with ink on it. A PDF whose pages repeat the
// first part looks right in a thumbnail and is useless in a player's hand, so this counts the
// pages, not the file size, and it counts the marks, not just the bytes.
import 'dart:ui' as ui;

import 'package:awtar/print/part_page.dart';
import 'package:awtar/print/part_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('four parts make four different pages, each with ink', () async {
    const sheets = [
      PartSheet(id: 'x', name: 'فلوت', role: 'اللحن', line: 'A5 B5 C6 D6', note: 'السطر الأعلى.'),
      PartSheet(id: 'x', name: 'بيانو', role: 'الكوردات والقاع', line: 'Am A3 C4 E4 · G G3 B3 D4', note: 'الكوردات.'),
      PartSheet(id: 'x', name: 'جيتار', role: 'الإيقاع', line: 'Am x02210 · G 320003 · F 133211', note: 'الأشكال.'),
      PartSheet(id: 'x', name: 'غنا', role: 'اللحن والكلام', line: 'Am G F E Am G F E', note: 'الغنا.'),
    ];

    final fingerprints = <int>{};
    for (var i = 0; i < sheets.length; i++) {
      final image = await paintPartPage(
        songTitle: 'كليب الفرقة',
        meta: 'A minor · 129 نبضة',
        sheet: sheets[i],
        pageNumber: i + 1,
        pageCount: sheets.length,
      );
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      expect(png, isNotNull, reason: 'page ${i + 1} painted nothing');
      final bytes = png!.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      fingerprints.add(bytes.fold<int>(17, (a, b) => (a * 31 + b) & 0x3fffffff));

      // A blank page would still differ from the others by a pixel of noise, so count the marks:
      // at least 1% of the paper must be darker than white.
      final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final px = raw!.buffer.asUint8List();
      var ink = 0;
      for (var p = 0; p < px.length; p += 4) {
        if (px[p] < 230 || px[p + 1] < 230 || px[p + 2] < 230) ink++;
      }
      image.dispose();
      final coverage = ink / (px.length / 4);
      expect(coverage, greaterThan(0.01),
          reason: 'page ${i + 1} is nearly blank (${(coverage * 100).toStringAsFixed(2)}% ink)');
    }

    expect(fingerprints.length, sheets.length,
        reason: 'two of the four pages came out identical');
  });
}
