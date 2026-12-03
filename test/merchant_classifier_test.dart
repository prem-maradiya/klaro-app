// Auto-labelling. Cases come from a real 1,491-debit SMS history, where the
// old brand list left 1,246 payments in the "needs label" tray.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/services/merchant_classifier.dart';

final owner = Owner(fullName: 'Prem Maradiya', email: 'premmaradiya333@gmail.com');

String? cat(String name, {String? upi}) =>
    MerchantClassifier.classify(merchant: name, upi: upi, owner: owner)?.category;

Expense pay(String merchant,
        {String? upi, bool labeled = false, String? category, int day = 2, int? id}) =>
    Expense(
      id: id,
      merchant: merchant,
      amount: 100,
      date: DateTime(2026, 12, day, 12),
      rawSms: '$merchant $day $id',
      upiId: upi ?? merchant,
      isLabeled: labeled,
      category: labeled ? category : null,
    );

void main() {
  group('brands and keywords', () {
    test('recognises real merchants, including bank-truncated names', () {
      expect(cat('EatClub'), 'Food');
      expect(cat('ETERNAL LIMITED'), 'Food');
      expect(cat('MERIDIAN ICE CREAM'), 'Food');
      expect(cat('SOUTH SPICE CAFE'), 'Food');
      expect(cat('Hardcastle Restauran'), 'Food');
      expect(cat('SHREE GANPATI TRAD'), 'Grocery');
      expect(cat('Air Fiber Payment 5G'), 'Bills');
      expect(cat('Ola Cabs'), 'Transport');
    });

    test('short brands never match inside other words', () {
      // "vi" (Vodafone Idea) used to file people and service shops as Bills.
      expect(MerchantClassifier.categoryFor('VISHAL SAMPAT KA'), isNull);
      expect(MerchantClassifier.categoryFor('Sanjay Service Sta'), isNull);
      expect(MerchantClassifier.categoryFor('MASTER PRUTHVIRAJ VI'), isNull);
      expect(MerchantClassifier.categoryFor('Smart Pune TNP8'), isNull);
    });
  });

  group('people', () {
    test('individuals become Personal', () {
      expect(cat('SAI DILIP JADHAV'), 'Personal');
      expect(cat('Mr  AMJAD MALIK  SHA'), 'Personal');
      expect(cat('q41x8s', upi: '9824012345@ybl'), 'Personal');
    });

    test('businesses and ambiguous single words are left for the user', () {
      expect(cat('SHREE SAI KRUPA'), isNull);
      expect(cat('AARADHYA ENTERPRIS'), isNull);
      expect(cat('Chatpata Junction'), isNull);
      expect(cat('DALARAM'), isNull);
      expect(cat('debited@sbi'), isNull);
    });
  });

  group('own accounts', () {
    test('payments to yourself are Transfer and kept out of the budget', () {
      for (final name in ['PREMKUMAR R MARADIYA', 'premmaradiya333-1@ok']) {
        final c = MerchantClassifier.classify(merchant: name, owner: owner)!;
        expect(c.category, 'Transfer', reason: name);
        expect(c.selfTransfer, isTrue, reason: name);
      }
    });

    test('sharing only a first name is not enough', () {
      final c = MerchantClassifier.classify(merchant: 'PREM KUMAR SHARMA', owner: owner);
      expect(c?.selfTransfer ?? false, isFalse);
    });

    test('no signed-in user, no self-transfer guess', () {
      final c = MerchantClassifier.classify(merchant: 'PREMKUMAR R MARADIYA');
      expect(c?.selfTransfer ?? false, isFalse);
    });
  });

  test('same payee allows for bank truncation but not short collisions', () {
    expect(MerchantClassifier.samePayee('SHREE GANPATI T', 'SHREE GANPATI TRADER'), isTrue);
    expect(MerchantClassifier.samePayee('MOHIT MANOHAR PO', 'MOHIT MANOHAR POKALE'), isTrue);
    expect(MerchantClassifier.samePayee('SAI', 'SAI DILIP JADHAV'), isFalse);
  });

  group('provider', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('autoLabel clears the backlog and learns from earlier labels', () async {
      final p = ExpenseProvider.withExpenses([
        // The user labelled this shop once, long ago...
        pay('Sai Krupa Store', upi: 'SHREE SAI KRUPA', labeled: true, category: 'Grocery', day: 1),
        // ...so its later payments follow that label, not a guess.
        pay('SHREE SAI KRUPA', day: 2),
        pay('SAI DILIP JADHAV', day: 3),
        pay('PREMKUMAR R MARADIYA', day: 4),
        pay('DALARAM', day: 5),
      ])
        ..ownerOverride = owner;

      expect(await p.autoLabel(), 3);
      final byUpi = {for (final e in p.expenses) e.upiId: e};
      expect(byUpi['SHREE SAI KRUPA']!.merchant, 'Sai Krupa Store');
      expect(byUpi['SHREE SAI KRUPA']!.category, 'Grocery');
      expect(byUpi['SAI DILIP JADHAV']!.category, 'Personal');
      final self = byUpi['PREMKUMAR R MARADIYA']!;
      expect(self.category, 'Transfer');
      expect(self.inBudget, isFalse); // not spending
      expect(byUpi['DALARAM']!.needsLabel, isTrue); // genuinely unknown
    });

    test('a learned label keeps the fuller bank name when not renamed', () async {
      final p = ExpenseProvider.withExpenses([
        pay('AJINKYA SHIVANA', labeled: true, category: 'Transfer', day: 1),
        pay('AJINKYA SHIVANAND', day: 2),
      ]);
      await p.autoLabel();
      final e = p.expenses.firstWhere((x) => x.upiId == 'AJINKYA SHIVANAND');
      expect(e.category, 'Transfer');
      expect(e.merchant, 'AJINKYA SHIVANAND');
    });

    test('labelling one payment labels its unlabelled repeats', () async {
      final first = pay('SHREE SAI KRUPA', day: 1);
      final p = ExpenseProvider.withExpenses([
        first,
        pay('SHREE SAI KRUPA', day: 2),
        pay('SHREE SAI KRUPA TRAD', day: 3), // truncated differently
        pay('OTHER SHOP NAME', day: 4),
      ]);
      final others = await p.labelExpense(
          expense: first, merchant: 'Sai Krupa', category: 'Grocery');
      expect(others, 2);
      expect(p.unlabeled.map((e) => e.merchant), ['OTHER SHOP NAME']);
    });
  });
}
