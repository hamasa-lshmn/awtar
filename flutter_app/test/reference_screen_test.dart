import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:awtar/screens/reference_screen.dart';
import 'package:awtar/theory/scales.dart';

void main() {
  testWidgets('the reference screen has both tabs and the scales content', (tester) async {
    // a tall surface, so every scale row is laid out and findable: a lazily built list would
    // otherwise only have the rows that fit a phone-shaped test window
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: ReferenceScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    // both tabs exist, labelled as he asked
    expect(find.text('المقامات'), findsOneWidget);
    expect(find.text('السكيلز'), findsOneWidget);

    // switch to the scales tab
    await tester.tap(find.text('السكيلز'));
    await tester.pumpAndSettle();

    // the root picker offers all twelve notes, Arabic and the letter together
    for (var i = 0; i < noteNamesAr.length; i++) {
      expect(find.text('${noteNamesAr[i]} ${noteNamesEn[i]}'), findsWidgets,
          reason: 'root ${noteNamesAr[i]}');
    }

    // every scale is listed
    for (final s in scales) {
      expect(find.text(s.nameAr), findsWidgets, reason: s.nameEn);
    }

    // the selected scale is spelled out for the selected root: C major by default
    expect(find.text('ماچور من دو'), findsOneWidget);
    // the pattern is still there under the chips, and the chips carry the note names with the
    // step that leads to each one
    expect(find.textContaining('ك ك ن ك ك ك ن'), findsWidgets);
    expect(find.textContaining('نغمات السلم'), findsOneWidget);
    // the chips carry the note and its letter together
    expect(find.textContaining('دو C'), findsWidgets);
    expect(find.textContaining('ري D'), findsWidgets);
    for (final note in ['دو', 'ري', 'مي', 'فا', 'صول', 'لا', 'سي']) {
      expect(find.textContaining(note), findsWidgets);
    }

    // and it can be played
    expect(find.text('اسمع السكيل'), findsOneWidget);
  });

  testWidgets('changing the root respells the scale', (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: ReferenceScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('السكيلز'));
    await tester.pumpAndSettle();

    // pick A as the root
    await tester.tap(find.text('لا A').first);
    await tester.pumpAndSettle();
    expect(find.text('ماچور من لا'), findsOneWidget);
  });
}
