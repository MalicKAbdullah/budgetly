import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/budgets.dart';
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

final _loan = Txn(
  id: 'loan',
  type: TxnType.expense,
  amountMinor: 50000,
  date: DateTime(2026, 3, 1),
  accountId: 'cash',
  note: 'Dinner',
  reimbursableMinor: 50000,
  counterparty: 'Ali',
  splits: const [TxnSplit(personId: 'ali', amountMinor: 50000)],
  createdAt: _created,
);

Txn _income(int minor) => Txn(
  id: 'in',
  type: TxnType.income,
  amountMinor: minor,
  date: DateTime(2026, 3, 9),
  accountId: 'cash',
  note: 'From Ali',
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
  Future<void> pickAli(WidgetTester tester) =>
      tapAndSettle(tester, find.text('Owes you Rs 500'));

  appTest(
    'linking saved income to a balance turns it into a repayment once '
    'confirmed',
    seed: _data([_loan, _income(20000)]),
    location: '/txn/in',
    body: (tester, app) async {
      await pickAli(tester);
      expect(find.textContaining('Ali will still owe you Rs 300'), findsOne);
      await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Settle'));

      final data = await app.stored();
      final linked = data.txnById('in')!;
      expect(data.txns, hasLength(2));
      expect(linked.settlement, isTrue);
      expect(linked.personId, 'ali');
      expect(linked.amountMinor, 20000);
      expect(linked.note, 'From Ali');
      expect(PeopleLedger.totalOwedToYouMinor(data), 30000);
      expect(Budgets.totalIncomeInMonthMinor(data, DateTime(2026, 3)), 0);
    },
  );

  appTest(
    'cancelling the link leaves the income as it was',
    seed: _data([_loan, _income(20000)]),
    location: '/txn/in',
    body: (tester, app) async {
      await pickAli(tester);
      await tapAndSettle(tester, find.text('Cancel'));

      final data = await app.stored();
      expect(data.txnById('in')!.settlement, isFalse);
      expect(PeopleLedger.totalOwedToYouMinor(data), 50000);
    },
  );

  appTest(
    'income larger than the balance is not offered as a repayment',
    seed: _data([_loan, _income(50001)]),
    location: '/txn/in',
    body: (tester, app) async {
      expect(find.text('Settles a balance?'), findsNothing);
      expect(find.text('From Ali'), findsOneWidget);
    },
  );

  appTest(
    'a split expense shows how much is left and leads to the person',
    seed: _data([
      _loan,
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
    location: '/txn/loan',
    body: (tester, app) async {
      expect(find.text('Owed back to you'), findsOneWidget);
      expect(find.textContaining('Rs 200 of Rs 500 settled'), findsOneWidget);
      expect(figure(30000), findsOneWidget);

      await tapAndSettle(tester, find.text('Ali · Rs 500'));
      expect(find.text('Ali owes you'), findsOneWidget);
    },
  );
}
