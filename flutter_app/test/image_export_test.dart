import 'dart:io';
import 'package:awtar/models/song_analysis.dart';
import 'package:awtar/screens/band_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The picture a player gets when he taps "صورة" on a part.
///
/// This runs the real export path: the card is painted by Flutter's own renderer, encoded as PNG,
/// and handed to the platform channel. The bytes the channel receives are written to /tmp so the
/// image itself can be looked at, not just its size.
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

  testWidgets('a part card exports as a PNG of its own size', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final sent = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('awtar/export'),
      (call) async {
        expect(call.method, 'savePng');
        final args = call.arguments as Map<Object?, Object?>;
        sent.add(args);
        final bytes = args['bytes']! as Uint8List;
        File('/tmp/export.png').writeAsBytesSync(bytes);
        return <String, Object?>{'folder': 'Pictures/Awtar', 'name': args['name']};
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('awtar/export'), null));

    final song = await SongAnalysis.loadAsset('assets/demo/band_analysis.json');
    await tester.pumpWidget(MaterialApp(home: BandScreen(song: song)));
    await tester.pumpAndSettle();

    expect(find.text('صورة'), findsWidgets);
    await tester.tap(find.text('صورة').first);
    // the picture is painted and encoded off the test's fake clock, so let real work happen
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.pumpAndSettle();

    expect(sent, hasLength(1));
    final name = sent.single['name']! as String;
    // whichever card the first button belongs to: the name carries the part and the bars shown
    expect(name, startsWith('awtar-'));
    expect(name, endsWith('-bars-1-8.png'));

    final bytes = sent.single['bytes']! as Uint8List;
    expect(bytes.length, greaterThan(20000), reason: 'a real picture, not an empty frame');
    expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10], reason: 'PNG signature');
    final header = ByteData.sublistView(bytes.sublist(0, 24));
    final width = header.getUint32(16);
    final height = header.getUint32(20);
    // the card is 346 logical pixels wide at 3x, and taller than it is wide-but-one-line
    expect(width, inInclusiveRange(1000, 1100));
    expect(height, greaterThan(200));

    // the picture went where the platform side said, and the card says so
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Pictures/Awtar'), findsOneWidget);
  });
}
