// Accessibility guardrails, checked by Flutter's own guideline matchers (the
// same rules Android's Accessibility Scanner and Play's pre-launch report use):
//  - text contrast at least 4.5:1 (WCAG AA),
//  - every tappable thing has a label a screen reader can announce,
//  - tap targets at least 48x48 dp.
// Screens that need a signed-in session or plugins are covered by their own
// widget tests; these are the first screens every new user sees.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/screens/data_disclosure_screen.dart';
import 'package:expense_tracker/screens/login_screen.dart';
import 'package:expense_tracker/theme/klaro.dart';

void main() {
  Future<void> check(WidgetTester tester, Widget screen) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(theme: Klaro.theme(), home: screen));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  }

  testWidgets('data disclosure screen', (tester) async {
    await check(tester, const DataDisclosureScreen());
  });

  testWidgets('login screen', (tester) async {
    await check(tester, const LoginScreen());
  });
}
