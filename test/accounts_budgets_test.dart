import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/category.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_harness.dart';

final _created = DateTime(2026, 1, 1);
final _now = DateTime.now();
final _thisMonth = DateTime(_now.year, _now.month);
final _lastMonth = DateTime(_now.year, _now.month - 1, 15);

Account _account(String id, String name, int opening) => Account(
  id: id,
  name: name,
  type: AccountType.bank,
  openingBalanceMinor: opening,
  createdAt: _created,
);

Txn _txn(
  String id,
  int minor, {
  TxnType type = TxnType.expense,
  String account = 'bank',
  String? to,
  String? category,
  DateTime? date,
}) => Txn(
  id: id,
  type: type,
  amountMinor: minor,
  date: date ?? _thisMonth,
  accountId: account,
  toAccountId: to,
  categoryId: category,
  createdAt: _created,
);

AppData _data({
  List<Txn> txns = const [],
  List<Category> categories = const [],
}) => AppData(
  currency: Currencies.pkr,
  accounts: [
    _account('bank', 'Meezan', 1000000),
    _account('cash', 'Wallet', 50000),
  ],
  categories: categories,
  txns: txns,
);

Category _category(String id, String name, int budget) => Category(
  id: id,
  name: name,
  monthlyBudgetMinor: budget,
  createdAt: _created,
);

void main() {
  group('accounts', () {
    final history = [
      _txn('spend', 120000),
      _txn('pay', 500000, type: TxnType.income),
      _txn('atm', 200000, type: TxnType.transfer, to: 'cash'),
      _txn('snack', 10000, account: 'cash'),
    ];

    appTest(
      'balances follow income, spending and transfers',
      seed: _data(txns: history),
      location: '/accounts',
      body: (tester, app) async {
        // Bank: 10,000 − 1,200 + 5,000 − 2,000. Wallet: 500 + 2,000 − 100.
        expect(figure(1180000), findsOneWidget);
        expect(figure(240000), findsOneWidget);
        expect(figure(1420000), findsOneWidget);
      },
    );

    appTest(
      'a new account is stored with its opening balance',
      seed: _data(),
      location: '/accounts',
      body: (tester, app) async {
        await tapAndSettle(tester, find.byTooltip('Add account'));
        await tester.enterText(field('Name'), ' Easypaisa ');
        await tapAndSettle(tester, find.text('Wallet').last);
        await tester.enterText(field('Opening balance'), '1,234.50');
        await tapAndSettle(tester, find.text('Save account'));

        final added = (await app.stored()).accounts.last;
        expect(added.name, 'Easypaisa');
        expect(added.type, AccountType.wallet);
        expect(added.openingBalanceMinor, 123450);
      },
    );

    appTest(
      'archiving keeps the history and leaves the account out of the total',
      seed: _data(txns: history),
      location: '/accounts',
      body: (tester, app) async {
        await tapAndSettle(tester, find.text('Wallet'));
        await tapAndSettle(tester, find.byType(SwitchListTile));
        await tapAndSettle(tester, find.text('Save account'));

        final data = await app.stored();
        expect(data.accountById('cash')!.archived, isTrue);
        expect(data.accountById('cash')!.openingBalanceMinor, 50000);
        expect(data.txns, hasLength(4));
        expect(figure(1180000), findsNWidgets(2));
        expect(find.text('1 active account'), findsOneWidget);
      },
    );

    appTest(
      'deleting asks first, then takes the account and every transaction that '
      'touches it',
      seed: _data(
        txns: [
          ...history,
          _txn('own', 5000, account: 'cash'),
          _txn(
            'deposit',
            3000,
            type: TxnType.transfer,
            account: 'cash',
            to: 'bank',
          ),
        ],
      ),
      location: '/accounts',
      body: (tester, app) async {
        await tester.longPress(find.text('Meezan'));
        await tester.pumpAndSettle();
        await tapAndSettle(tester, find.text('Cancel'));
        expect((await app.stored()).accounts, hasLength(2));

        await tester.longPress(find.text('Meezan'));
        await tester.pumpAndSettle();
        await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Delete'));

        final data = await app.stored();
        expect(data.accounts.single.id, 'cash');
        expect(data.txns.map((t) => t.id), ['snack', 'own']);
      },
    );
  });

  group('budgets', () {
    appTest(
      'the month counts only this month against each budget and flags the '
      'overspent one',
      seed: _data(
        categories: [
          _category('food', 'Food', 100000),
          _category('fun', 'Fun', 50000),
        ],
        txns: [
          _txn('a', 40000, category: 'food'),
          _txn('b', 70000, category: 'fun'),
          _txn('old', 99900, category: 'food', date: _lastMonth),
          _txn('none', 5000),
          _txn('salary', 900000, type: TxnType.income),
        ],
      ),
      location: '/budgets',
      body: (tester, app) async {
        // Spent 400 + 700 + 50 uncategorized; budgeted 1,100 of 1,500.
        expect(figure(115000), findsOneWidget);
        expect(find.text('Rs 1,100 of Rs 1,500 budgeted'), findsOneWidget);
        expect(find.text('1 category'), findsOneWidget);
        expect(find.text('Rs 600 left'), findsOneWidget);
        expect(find.text('Rs 200 over'), findsOneWidget);
        expect(find.text('Uncategorized'), findsOneWidget);
      },
    );

    appTest(
      'a new category is stored with its budget and savings rule',
      seed: _data(),
      location: '/budgets',
      body: (tester, app) async {
        await tapAndSettle(tester, find.text('Category'));
        await tester.enterText(field('Name'), 'Fund');
        await tester.enterText(field('Monthly budget (optional)'), '2500');
        await tapAndSettle(tester, find.text('Adds to savings'));
        await tapAndSettle(tester, find.text('Save category'));

        final category = (await app.stored()).categories.single;
        expect(category.name, 'Fund');
        expect(category.monthlyBudgetMinor, 250000);
        expect(category.savingsEffect, SavingsEffect.addsToSavings);
      },
    );

    appTest(
      'clearing the budget field removes the budget from the same category',
      seed: _data(categories: [_category('food', 'Food', 100000)]),
      location: '/budgets',
      body: (tester, app) async {
        await tapAndSettle(tester, find.text('Food'));
        await tester.enterText(field('Monthly budget (optional)'), '');
        await tapAndSettle(tester, find.text('Save category'));

        final category = (await app.stored()).categories.single;
        expect(category.id, 'food');
        expect(category.monthlyBudgetMinor, 0);
        expect(find.text('No budget set'), findsOneWidget);
      },
    );

    appTest(
      'a budget that is not an amount is not saved',
      seed: _data(categories: [_category('food', 'Food', 100000)]),
      location: '/budgets',
      body: (tester, app) async {
        await tapAndSettle(tester, find.text('Food'));
        await tester.enterText(field('Monthly budget (optional)'), '12x');
        await tapAndSettle(tester, find.text('Save category'));

        expect(find.text('Edit category'), findsOneWidget);
        expect(
          (await app.stored()).categories.single.monthlyBudgetMinor,
          100000,
        );
      },
    );

    appTest(
      'deleting a category asks first and keeps its spending, as '
      'uncategorized',
      seed: _data(
        categories: [_category('food', 'Food', 100000)],
        txns: [_txn('a', 40000, category: 'food')],
      ),
      location: '/budgets',
      body: (tester, app) async {
        await tester.longPress(find.text('Food'));
        await tester.pumpAndSettle();
        await tapAndSettle(tester, find.text('Cancel'));
        expect((await app.stored()).categories, hasLength(1));

        await tester.longPress(find.text('Food'));
        await tester.pumpAndSettle();
        await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Delete'));

        final data = await app.stored();
        expect(data.categories, isEmpty);
        expect(data.txns.single.amountMinor, 40000);
        expect(find.text('Uncategorized'), findsOneWidget);
        expect(figure(40000), findsNWidgets(2));
      },
    );
  });
}
