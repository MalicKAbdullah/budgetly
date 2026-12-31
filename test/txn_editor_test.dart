import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/people.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/person.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/models/txn_split.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_harness.dart';

final _created = DateTime(2026, 1, 1);

Txn _txn(String id, int minor) => Txn(
  id: id,
  type: TxnType.expense,
  amountMinor: minor,
  date: DateTime(2026, 3, 4),
  accountId: 'cash',
  note: 'Groceries',
  createdAt: _created,
);

AppData _data(List<Txn> txns) => AppData(
  currency: Currencies.pkr,
  accounts: [
    Account(
      id: 'cash',
      name: 'Cash',
      type: AccountType.cash,
      createdAt: _created,
    ),
  ],
  people: const [Person(id: 'ali', name: 'Ali')],
  txns: txns,
);

void main() {
  appTest(
    'editing a transaction changes it in place and keeps its date',
    seed: _data([_txn('a', 10000), _txn('b', 20000)]),
    location: '/txn/a',
    body: (tester, app) async {
      await tester.enterText(find.byType(TextField).first, '1,234.56');
      await tapAndSettle(tester, find.text('Save'));

      final txns = (await app.stored()).txns;
      expect(txns.map((t) => t.id), ['a', 'b']);
      expect(txns.first.amountMinor, 123456);
      expect(txns.first.date, DateTime(2026, 3, 4));
      expect(txns.first.note, 'Groceries');
      expect(txns.last.amountMinor, 20000);
    },
  );

  appTest(
    'deleting from the editor removes only that transaction',
    seed: _data([_txn('a', 10000), _txn('b', 20000)]),
    location: '/txn/a',
    body: (tester, app) async {
      await tapAndSettle(tester, find.byTooltip('Delete'));

      expect((await app.stored()).txns.single.id, 'b');
    },
  );

  appTest(
    'a repayment links back to the person it settles with',
    seed: _data([
      PeopleLedger.settlementTxn(
        id: 'back',
        person: 'Ali',
        personId: 'ali',
        kind: DebtKind.owedToYou,
        amountMinor: 20000,
        accountId: 'cash',
        date: DateTime(2026, 3, 5),
        createdAt: _created,
      ),
    ]),
    location: '/txn/back',
    body: (tester, app) async {
      await tapAndSettle(
        tester,
        find.text('Open the balance with this person'),
      );

      expect(find.text('Settlements'), findsOneWidget);
      expect(find.text('Ali'), findsWidgets);
    },
  );

  appTest(
    'editing a repayment keeps it a repayment to the same person',
    seed: _data([
      PeopleLedger.settlementTxn(
        id: 'back',
        person: 'Ali',
        personId: 'ali',
        kind: DebtKind.owedToYou,
        amountMinor: 20000,
        accountId: 'cash',
        date: DateTime(2026, 3, 5),
        createdAt: _created,
      ),
    ]),
    location: '/txn/back',
    body: (tester, app) async {
      await tester.enterText(find.byType(TextField).first, '250');
      await tapAndSettle(tester, find.text('Save'));

      final saved = (await app.stored()).txns.single;
      expect(saved.amountMinor, 25000);
      expect(saved.settlement, isTrue);
      expect(saved.personId, 'ali');
      expect(saved.counterparty, 'Ali');
      expect(saved.type, TxnType.income);
    },
  );

  final full = Txn(
    id: 'full',
    type: TxnType.expense,
    amountMinor: 50000,
    date: DateTime(2026, 3, 4, 18, 30),
    accountId: 'cash',
    note: 'Flights',
    reimbursableMinor: 30000,
    counterparty: 'Ali',
    splits: const [TxnSplit(personId: 'ali', amountMinor: 30000)],
    savingsEffectMinor: -10000,
    receivableCountsAsSavings: true,
    createdAt: _created,
  );

  appTest(
    'saving an unchanged transaction stores exactly what was there',
    seed: _data([full]),
    location: '/txn/full',
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Save'));

      expect((await app.stored()).txns.single.toJson(), full.toJson());
    },
  );

  appTest(
    'a transaction whose category was deleted can be edited and saved',
    seed: _data([_txn('a', 10000).copyWith(categoryId: 'gone')]),
    location: '/txn/a',
    body: (tester, app) async {
      expect(tester.takeException(), isNull);
      expect(find.text('Uncategorized'), findsOneWidget);
      await tapAndSettle(tester, find.text('Save'));

      expect((await app.stored()).txns.single.categoryId, isNull);
    },
  );

  appTest(
    'a transaction on a deleted account asks for one before saving',
    seed: _data([_txn('a', 10000).copyWith(accountId: 'gone')]),
    location: '/txn/a',
    body: (tester, app) async {
      expect(tester.takeException(), isNull);
      await tapAndSettle(tester, find.text('Save'));

      expect(find.text('Choose an account.'), findsOneWidget);
      expect((await app.stored()).txns.single.accountId, 'gone');
    },
  );
}
