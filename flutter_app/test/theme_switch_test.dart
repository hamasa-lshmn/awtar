import 'package:awtar/l10n/strings.dart';
import 'package:awtar/screens/home_screen.dart';
import 'package:awtar/theme/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the masthead switch turns the app dark and back', (tester) async {
    final language = LanguageController(AppLang.ar);
    final palette = PaletteController(AppBrightness.light);
    await tester.pumpWidget(ThemeScope(
      controller: palette,
      child: L10n(
        controller: language,
        child: const MaterialApp(home: HomeScreen()),
      ),
    ));
    await tester.pump();

    expect(Palette.isDark, isFalse);
    // the icon shows the mode the app is in: a moon while it is light
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.dark_mode_outlined));
    await tester.pump();
    expect(Palette.isDark, isTrue, reason: 'the tap has to reach the palette');
    expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.light_mode_outlined));
    await tester.pump();
    expect(Palette.isDark, isFalse);
  });
}
