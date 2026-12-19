import 'dart:io';
import 'dart:ui' as ui;

import 'package:awtar/export/pdf.dart';
import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/screens/band_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// What a player gets when he exports a part: the picture, and the PDF of the whole band.
///
/// These run the real export path: the cards are painted by Flutter's own renderer, encoded by the
/// framework, and handed to the platform channel. The bytes the channel receives are written to
/// /tmp so the picture and the PDF can be opened and looked at, not just measured.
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

  Future<List<Map<Object?, Object?>>> openBand(WidgetTester tester, String saveAs) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final sent = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('awtar/export'),
      (call) async {
        expect(call.method, 'saveFile');
        final args = call.arguments as Map<Object?, Object?>;
        sent.add(args);
        File(saveAs).writeAsBytesSync(args['bytes']! as Uint8List);
        return <String, Object?>{'folder': 'Pictures/Awtar', 'name': args['name']};
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('awtar/export'), null));
    final song = await SongAnalysis.loadAsset('assets/demo/band_analysis.json');
    await tester.pumpWidget(MaterialApp(home: BandScreen(song: song)));
    await tester.pumpAndSettle();
    return sent;
  }

  /// Painting a picture and encoding it happens off the test's fake clock: alternate real time
  /// with a pump until the export reaches the channel, so neither half can wait on the other.
  Future<void> settleExport(WidgetTester tester, List<Map<Object?, Object?>> sent) async {
    for (var i = 0; i < 30 && sent.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('a part card exports as a PNG of its own size', (tester) async {
    final sent = await openBand(tester, '/tmp/export.png');

    expect(find.text('صورة'), findsWidgets);
    await tester.tap(find.text('صورة').first);
    await settleExport(tester, sent);

    expect(sent, hasLength(1));
    final name = sent.single['name']! as String;
    // whichever card the first button belongs to: the name carries the part and the bars shown
    expect(name, startsWith('awtar-'));
    expect(name, endsWith('-bars-1-8.png'));
    expect(sent.single['mime'], 'image/png');

    final bytes = sent.single['bytes']! as Uint8List;
    expect(bytes.length, greaterThan(20000), reason: 'a real picture, not an empty frame');
    expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10], reason: 'PNG signature');
    final header = ByteData.sublistView(bytes.sublist(0, 24));
    final width = header.getUint32(16);
    final height = header.getUint32(20);
    // the card is 346 logical pixels wide at 3x, and taller than a single line of type
    expect(width, inInclusiveRange(1000, 1100));
    expect(height, greaterThan(200));

    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Pictures/Awtar'), findsOneWidget);
  });

  test('the PDF writer makes a file a reader can open', () {
    // a flat grey page and a striped one, so the compressor has something real to do
    final flat = Uint8List(400 * 120 * 3)..fillRange(0, 400 * 120 * 3, 240);
    final stripes = Uint8List(400 * 120 * 3);
    for (var y = 0; y < 120; y++) {
      for (var x = 0; x < 400; x++) {
        final i = (y * 400 + x) * 3;
        final ink = (x ~/ 20 + y ~/ 20).isEven ? 30 : 250;
        stripes[i] = ink;
        stripes[i + 1] = ink;
        stripes[i + 2] = ink;
      }
    }
    final bytes = buildPdf([
      PdfImagePage(rgb: flat, width: 400, height: 120),
      PdfImagePage(rgb: stripes, width: 400, height: 120),
    ]);
    final text = String.fromCharCodes(bytes);
    expect(text.startsWith('%PDF-1.4'), isTrue);
    expect(text, contains('/Count 2'));
    expect(text, contains('/MediaBox [0 0 595.28 841.89]'));
    // the xref table points at objects that really start there
    final startxref = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(text)!.group(1)!);
    expect(text.substring(startxref, startxref + 4), 'xref');
    // every object has a line in the table, so a reader can find it
    expect(RegExp(r"00000 n ").allMatches(text).length, 8);
    File('/tmp/pdf-writer.pdf').writeAsBytesSync(bytes);
  });
}
