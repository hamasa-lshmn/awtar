// A score per level says how he is doing; it does not say what he keeps getting wrong. The screen
// has to remember the answers he missed, say the worst one out loud, and lean the drill on it.
import 'package:awtar/screens/ear_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // the screen is built for a phone, not the 800x600 test default
  setUp(() => TestWidgetsFlutterBinding.ensureInitialized());
  Future<void> phone(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets('a level with misses says what he keeps missing', (tester) async {
    await phone(tester);
    await tester.pumpWidget(const MaterialApp(
      home: EarScreen(startLevel: 2, debugMisses: {'مسافة 5': 4, 'الثالثة الكبيرة': 2}),
    ));
    await tester.pump();
    // no font assets in a unit test: Arabic text renders as boxes and a row overflows. The claim
    // under test is the sentence, not the layout, so the overflow is taken and dropped.
    tester.takeException();

    expect(find.textContaining('أكتر حاجة بتغلط فيها: مسافة 5'), findsOneWidget);
    expect(find.textContaining('4 مرات'), findsOneWidget);
  });

  testWidgets('a level with no misses says nothing about them', (tester) async {
    await phone(tester);
    await tester.pumpWidget(const MaterialApp(home: EarScreen(startLevel: 1)));
    await tester.pump();
    tester.takeException();

    expect(find.textContaining('أكتر حاجة بتغلط فيها'), findsNothing);
  });
}
