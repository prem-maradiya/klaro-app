// The SMS/contacts disclosure (a Google Play "prominent disclosure"): only an
// explicit tap on Continue counts as consent — never back or dismissal.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/screens/data_disclosure_screen.dart';

void main() {
  Future<bool?> open(WidgetTester tester, Future<void> Function() act) async {
    bool? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => const DataDisclosureScreen()));
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await act();
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('explains SMS and contacts use before asking', (tester) async {
    await open(tester, () async {
      expect(find.text('Your SMS messages'), findsOneWidget);
      expect(find.text('Your contacts'), findsOneWidget);
      expect(find.textContaining('never uploaded'), findsWidgets);
    });
  });

  testWidgets('Continue is consent', (tester) async {
    expect(await open(tester, () => tester.tap(find.text('Continue'))), isTrue);
  });

  testWidgets('Not now declines', (tester) async {
    expect(
        await open(tester, () => tester.tap(find.textContaining('Not now'))),
        isFalse);
  });

  testWidgets('system back declines rather than consenting', (tester) async {
    expect(
        await open(tester, () async {
          await tester.binding.handlePopRoute();
        }),
        isFalse);
  });
}
