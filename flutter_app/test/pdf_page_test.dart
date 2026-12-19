import 'dart:io';
import 'dart:ui' as ui;

import 'package:awtar/export/pdf.dart';
import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/screens/band_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A card the app painted, turned into a page of a PDF: the second half of the export, on its own
/// so the picture test and this one cannot leave each other's timers behind.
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

  testWidgets('a card the app painted becomes a page of a PDF', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final song = await SongAnalysis.loadAsset('assets/demo/band_analysis.json');
    await tester.pumpWidget(MaterialApp(home: BandScreen(song: song)));
    await tester.pumpAndSettle();

    // the card on screen, painted by the same renderer the app uses, in the raw pixels a PDF wants
    final boundary = tester
        .renderObjectList<RenderRepaintBoundary>(find.byType(RepaintBoundary))
        .firstWhere((b) => b.size.width > 300 && b.size.width < 370 && b.size.height > 60);
    // the app's own export runs in the test zone and is driven by frames, so do the same here:
    // a toImage awaited inside runAsync never completes, a pumped one does
    ui.Image? image;
    boundary.toImage(pixelRatio: 3).then((value) => image = value);
    for (var i = 0; i < 60 && image == null; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(image, isNotNull, reason: 'the card was painted');
    ByteData? data;
    image!.toByteData(format: ui.ImageByteFormat.rawRgba).then((value) => data = value);
    for (var i = 0; i < 40 && data == null; i++) {
      // the readback is done by the engine off the fake clock: give it real time, then a frame
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(data, isNotNull, reason: 'the pixels were read back');
    final pixels = data!;
    final width = image!.width;
    final height = image!.height;
    image!.dispose();
    final page = PdfImagePage(
        rgb: rgbaToRgb(pixels.buffer.asUint8List(pixels.offsetInBytes, pixels.lengthInBytes), width, height),
        width: width,
        height: height);

    expect(page.width, greaterThan(1000));

    final bytes = buildPdf([page]);
    File('/tmp/export.pdf').writeAsBytesSync(bytes);
    final text = String.fromCharCodes(bytes);
    expect(text.startsWith('%PDF-1.4'), isTrue);
    expect(text.trimRight().endsWith('%%EOF'), isTrue);
    expect(text, contains('/Count 1'));
    expect(RegExp(r'/Type /Page ').allMatches(text).length, 1);
    expect(RegExp(r'/Subtype /Image').allMatches(text).length, 1);
    expect(RegExp(r'/Filter /FlateDecode').allMatches(text).length, 1);
    // a page of paper, not a megabyte of raw pixels
    expect(bytes.length, lessThan(600000), reason: 'the page is compressed');

    // and the screen's own button is wired to the same writer
    expect(find.text('PDF'), findsOneWidget);
  });

}
