// "vs last month" on the Trends tab must compare like with like. Regression
// guard for a bug seen on a phone (2026-12-03): three days of December were
// compared with all of November and the app reported "−80% vs last month".
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';

Expense spend(double amount, DateTime date,
        {bool income = false, bool inBudget = true}) =>
    Expense(
      merchant: 'Shop',
      amount: amount,
      date: date,
      rawSms: 'Shop $amount ${date.toIso8601String()}',
      isLabeled: true,
      category: income ? 'Income' : 'Food',
      direction: income ? 'credit' : 'debit',
      inBudget: inBudget,
    );

void main() {
  test('compares this month so far with the same days of last month', () {
    final now = DateTime(2026, 12, 3, 21, 0);
    final p = ExpenseProvider.withExpenses([
      spend(100, DateTime(2026, 12, 2, 10)),
      spend(50, DateTime(2026, 12, 3, 9)),
      spend(120, DateTime(2026, 11, 1, 10)), // inside Nov 1–3
      spend(30, DateTime(2026, 11, 3, 23)), // still inside (whole day)
      spend(5000, DateTime(2026, 11, 20, 10)), // later in Nov: excluded
    ]);
    final r = p.spendVsSameDaysLastMonth(now: now);
    expect(r.days, 3);
    expect(r.current, 150);
    expect(r.previous, 150); // flat, not "−97%"
  });

  test('clamps to a shorter previous month (Mar 31 vs Feb)', () {
    final now = DateTime(2027, 3, 31, 12);
    final p = ExpenseProvider.withExpenses([
      spend(200, DateTime(2027, 2, 28, 12)),
      spend(10, DateTime(2027, 3, 1, 12)),
    ]);
    final r = p.spendVsSameDaysLastMonth(now: now);
    expect(r.days, 28);
    expect(r.previous, 200);
    expect(r.current, 10);
  });

  test('ignores income and out-of-budget one-offs, across a year boundary', () {
    final now = DateTime(2027, 1, 5, 12);
    final p = ExpenseProvider.withExpenses([
      spend(80, DateTime(2026, 12, 4, 12)),
      spend(9999, DateTime(2026, 12, 2, 12), income: true),
      spend(7777, DateTime(2026, 12, 3, 12), inBudget: false),
      spend(40, DateTime(2027, 1, 2, 12)),
    ]);
    final r = p.spendVsSameDaysLastMonth(now: now);
    expect(r.previous, 80);
    expect(r.current, 40);
  });
}
