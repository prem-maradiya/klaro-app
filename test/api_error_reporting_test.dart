// Server errors are reported to Sentry with the route only — never ids,
// categories, merchant names or query strings (this is a finance app).
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/services/api_service.dart';

void main() {
  String scrub(String url) => ReportingClient.scrubPath(Uri.parse(url));

  test('ids, categories and merchant names never leave the device', () {
    expect(scrub('https://api.x/expenses/812'), '/expenses/{x}');
    expect(scrub('https://api.x/budgets/Food'), '/budgets/{x}');
    expect(scrub('https://api.x/recurring/dismiss/NETFLIX%20AUTOPAY'),
        '/recurring/dismiss/{x}');
    expect(scrub('https://api.x/expenses?month=2026-12&limit=500'), '/expenses');
    expect(scrub('https://api.x/budgets/status?month=2026-12'), '/budgets/status');
  });
}
