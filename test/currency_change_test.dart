import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/category.dart';
import 'package:budgetly/src/core/models/person.dart';
import 'package:budgetly/src/core/models/recurring_template.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/models/txn_split.dart';
import 'package:budgetly/src/core/money/currency_change.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final jpy = Currencies.byCode('JPY');
  final usd = Currencies.byCode('USD');
  final kwd = Currencies.byCode('KWD');
  final created = DateTime(2026, 1, 1);

  AppData vault(
    Currency currency, {
    int amount = 125000,
    List<int> parts = const [20000, 30000],
  }) {
    final total = parts.fold(0, (s, p) => s + p);
    return AppData(
      currency: currency,
      accounts: [
        Account(
          id: 'a',
          name: 'Bank',
          type: AccountType.bank,
          openingBalanceMinor: 500000,
          createdAt: created,
        ),
      ],
      categories: [
        Category(
          id: 'c',
          name: 'Food',
          monthlyBudgetMinor: 100000,
          createdAt: created,
        ),
      ],
      people: const [
        Person(id: 'p', name: 'Ali'),
        Person(id: 'q', name: 'Sara'),
      ],
      txns: [
        Txn(
          id: 't',
          type: TxnType.expense,
          amountMinor: amount,
          reimbursableMinor: total,
          splits: [
            TxnSplit(personId: 'p', amountMinor: parts[0]),
            TxnSplit(personId: 'q', amountMinor: parts[1]),
          ],
          savingsEffectMinor: -10000,
          date: created,
          accountId: 'a',
          categoryId: 'c',
          createdAt: created,
        ),
      ],
      recurringTemplates: [
        RecurringTemplate(
          id: 'r',
          type: TxnType.expense,
          amountMinor: 30000,
          accountId: 'a',
          savingsEffectMinor: 4000,
          interval: RecurringInterval.monthly,
          nextRunDate: created,
          createdAt: created,
        ),
      ],
      savingsTargetMinor: 7000,
    );
  }

  List<int> everyAmount(AppData d) => [
    d.accounts.single.openingBalanceMinor,
    d.categories.single.monthlyBudgetMinor,
    d.txns.single.amountMinor,
    d.txns.single.reimbursableMinor,
    for (final s in d.txns.single.splits) s.amountMinor,
    d.txns.single.savingsEffectMinor!,
    d.recurringTemplates.single.amountMinor,
    d.recurringTemplates.single.savingsEffectMinor!,
    d.savingsTargetMinor,
  ];

  test('relabels without converting: 1,250.00 becomes 1,250', () {
    final change = CurrencyChange(vault(usd), jpy);
    expect(change.after.currency, jpy);
    expect(change.rounded, isEmpty);
    expect(everyAmount(change.after), [
      5000,
      1000,
      1250,
      500,
      200,
      300,
      -100,
      300,
      40,
      70,
    ]);
    expect(Money.format(change.after.txns.single.amountMinor, jpy), '¥1,250');
  });

  test('more decimal places and back again is lossless', () {
    for (final (from, to) in [(usd, kwd), (jpy, usd), (jpy, kwd)]) {
      final start = vault(from);
      final there = CurrencyChange(start, to);
      expect(there.rounded, isEmpty);
      final back = CurrencyChange(there.after, from);
      expect(back.rounded, isEmpty);
      expect(back.after.toJson(), start.toJson());
    }
  });

  test('lists every amount that would be rounded, and only those', () {
    final data = vault(usd, amount: 125050);
    final change = CurrencyChange(data, jpy);
    expect(change.rounded.single.before, 125050);
    expect(change.rounded.single.after, 1251);
    expect(change.rounded.single.what, startsWith('Food'));
    // The dataset it was planned from is untouched.
    expect(data.txns.single.amountMinor, 125050);
  });

  test('rounded split parts still add up to the rounded total', () {
    // 200.50 + 299.90 = 500.40: rounded one by one they would make 501.
    final change = CurrencyChange(vault(usd, parts: const [20050, 29990]), jpy);
    final t = change.after.txns.single;
    expect(t.reimbursableMinor, 500);
    expect(t.splits.map((s) => s.amountMinor), [200, 300]);
    expect(t.splitsBalanced, isTrue);
    expect(change.rounded.map((r) => r.what), [
      startsWith('Split of'),
      startsWith('Ali\'s share'),
      startsWith('Sara\'s share'),
    ]);
  });
}
