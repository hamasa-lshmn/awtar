import 'package:awtar/app_info.dart';
import 'package:awtar/screens/about_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The About screen is the one place a build can be identified from the phone.
void main() {
  testWidgets('the about screen prints the version, the commit and the build time', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
    expect(find.text('عن التطبيق'), findsOneWidget);
    expect(find.text(AppInfo.version), findsOneWidget);
    expect(find.text(AppInfo.shortCommit), findsOneWidget);
    // the build time, or the words for a build that did not come from CI
    expect(find.text(AppInfo.isLocalBuild ? 'بناء محلي، مش من الـ CI' : AppInfo.builtLabel),
        findsOneWidget);
    // the line he can copy into a message
    expect(find.textContaining('أوتار ${AppInfo.version}+${AppInfo.shortCommit}'), findsOneWidget);
  });

  test('a commit is cut to seven characters so it can be read out', () {
    expect(AppInfo.shortCommit.length, lessThanOrEqualTo(7));
  });
}
