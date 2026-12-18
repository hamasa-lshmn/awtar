import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/screens/reference_screen.dart';
import 'package:awtar/theory/scales.dart';

void main() {
  testWidgets('the reference screen has both tabs and the scales content', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ReferenceScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    // both tabs exist, labelled as he asked
    expect(find.text('المقامات'), findsOneWidget);
    expect(find.text('السكيلز'), findsOneWidget);

    // switch to the scales tab
    await tester.tap(find.text('السكيلز'));
    await tester.pumpAndSettle();

    // the root picker offers all twelve notes
    for (final name in noteNamesAr) {
      expect(find.text(name), findsWidgets, reason: 'root $name');
    }

    // every scale is listed
    for (final s in scales) {
      expect(find.text(s.nameAr), findsWidgets, reason: s.nameEn);
    }

    // the selected scale is spelled out for the selected root: C major by default
    expect(find.text('ماچور من دو'), findsOneWidget);
    expect(find.textContaining('W W H W W W H'), findsOneWidget);
    for (final note in ['دو', 'ري', 'مي', 'فا', 'صول', 'لا', 'سي']) {
      expect(find.text(note), findsWidgets);
    }

    // and it can be played
    expect(find.text('اسمع السكيل'), findsOneWidget);
  });

  testWidgets('changing the root respells the scale', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ReferenceScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('السكيلز'));
    await tester.pumpAndSettle();

    // pick A as the root
    await tester.tap(find.text('لا').first);
    await tester.pumpAndSettle();
    expect(find.text('ماچور من لا'), findsOneWidget);
  });
}
