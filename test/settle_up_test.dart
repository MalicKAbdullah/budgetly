import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/balances.dart';
import 'package:budgetly/src/core/logic/budgets.dart';
import 'package:budgetly/src/core/logic/people.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/person.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/models/txn_split.dart';
import 'package:budgetly/src/core/money/currency_change.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_harness.dart';

final _created = DateTime(2026, 1, 1);

Account _account(String id, String name) => Account(
  id: id,
  name: name,
  type: AccountType.cash,
  openingBalanceMinor: 1000000,
  createdAt: _created,
);

/// A dinner the owner paid for, [minor] of it owed back by Ali.
Txn _lent(String id, int minor, int day) => Txn(
  id: id,
  type: TxnType.expense,
  amountMinor: minor,
  date: DateTime(2026, 3, day),
  accountId: 'cash',
  reimbursableMinor: minor,
  counterparty: 'Ali',
  note: 'Loan $id',
  splits: [TxnSplit(personId: 'ali', amountMinor: minor)],
  createdAt: _created,
);

/// A bill Ali paid, the owner's [minor] share of it still to pay him.
Txn _borrowed(int minor) => Txn(
  id: 'borrowed',
  type: TxnType.expense,
  amountMinor: 0,
  date: DateTime(2026, 3, 5),
  accountId: 'cash',
  payableMinor: minor,
  counterparty: 'Ali',
  note: 'Cinema',
  splits: [TxnSplit(personId: 'ali', amountMinor: minor)],
  createdAt: _created,
);

AppData _data(List<Txn> txns) => AppData(
  currency: Currencies.pkr,
  accounts: [_account('cash', 'Cash'), _account('bank', 'Meezan')],
  people: const [Person(id: 'ali', name: 'Ali')],
  txns: txns,
);

void main() {
  Future<void> openSheet(WidgetTester tester) =>
      tapAndSettle(tester, find.text('Settle up'));
  Future<void> record(WidgetTester tester) =>
      tapAndSettle(tester, find.text('Record settlement'));

  appTest(
    'settling in full squares the person and puts the cash in the account '
    'without counting it as income',
    seed: _data([_lent('a', 30000, 1), _lent('b', 20000, 2)]),
    location: '/people/ali',
    body: (tester, app) async {
      expect(find.text('Ali owes you'), findsOneWidget);
      await openSheet(tester);
      expect(find.text('Ali pays you back'), findsOneWidget);
      await record(tester);

      final data = await app.stored();
      final settlement = data.txns.last;
      expect(settlement.type, TxnType.income);
      expect(settlement.settlement, isTrue);
      expect(settlement.amountMinor, 50000);
      expect(settlement.personId, 'ali');
      expect(settlement.accountId, 'cash');
      expect(PeopleLedger.forKey(data, 'ali')!.isClear, isTrue);
      // 10,000 opening − 500 lent + 500 back.
      expect(Balances.accountBalanceMinor(data, 'cash'), 1000000);
      expect(Budgets.totalIncomeInMonthMinor(data, settlement.date), 0);
      expect(find.text('Settled up'), findsOneWidget);
      expect(find.text('Settle up'), findsNothing);
    },
  );

  appTest(
    'a part settlement into another account clears the oldest loan first',
    seed: _data([_lent('new', 20000, 9), _lent('old', 30000, 1)]),
    location: '/people/ali',
    body: (tester, app) async {
      await openSheet(tester);
      await tester.enterText(field('Amount received'), '350');
      await tapAndSettle(tester, find.text('Cash').last);
      await tapAndSettle(tester, find.text('Meezan').last);
      await record(tester);

      final data = await app.stored();
      expect(data.txns.last.amountMinor, 35000);
      expect(data.txns.last.accountId, 'bank');
      final open = PeopleLedger.forKey(
        data,
        'ali',
      )!.openEntries(DebtKind.owedToYou);
      // The old 300 is gone and 50 of the new 200 with it.
      expect(open.single.txn.id, 'new');
      expect(open.single.outstandingMinor, 15000);
      expect(find.text('Loan old'), findsNothing);
      expect(find.text('Loan new'), findsOneWidget);
    },
  );

  appTest(
    'paying back what you owe records money going out, not spending',
    seed: _data([_borrowed(45000)]),
    location: '/people/ali',
    body: (tester, app) async {
      expect(find.text('You owe Ali'), findsOneWidget);
      await openSheet(tester);
      await record(tester);

      final data = await app.stored();
      final settlement = data.txns.last;
      expect(settlement.type, TxnType.expense);
      expect(settlement.amountMinor, 45000);
      expect(Balances.accountBalanceMinor(data, 'cash'), 955000);
      // The share Ali fronted is the March spending; paying it back adds none.
      expect(Budgets.totalSpentInMonthMinor(data, DateTime(2026, 3)), 45000);
      expect(Budgets.totalSpentInMonthMinor(data, settlement.date), 0);
      expect(PeopleLedger.forKey(data, 'ali')!.isClear, isTrue);
    },
  );

  appTest(
    'a zero settlement is refused and records nothing',
    seed: _data([_lent('a', 30000, 1)]),
    location: '/people/ali',
    body: (tester, app) async {
      await openSheet(tester);
      await tester.enterText(field('Amount received'), '0');
      await record(tester);

      expect(find.text('Enter a valid amount.'), findsOneWidget);
      expect((await app.stored()).txns, hasLength(1));
    },
  );

  appTest(
    'debts in both directions show both totals and the net',
    seed: _data([_lent('a', 50000, 1), _borrowed(20000)]),
    location: '/people/ali',
    body: (tester, app) async {
      expect(find.text('Ali owes you'), findsOneWidget);
      // 500 lent, 200 borrowed: net 300.
      expect(figure(30000), findsOneWidget);
      expect(find.text('Loan a'), findsOneWidget);
      expect(find.text('Cinema'), findsOneWidget);
    },
  );

  Future<AppData> settle(
    WidgetTester tester,
    AppHarness app, {
    String? amount,
  }) async {
    await openSheet(tester);
    if (amount != null) {
      await tester.enterText(field('Amount received'), amount);
    }
    await record(tester);
    return app.stored();
  }

  for (final (title, amount, cash) in [
    ('paying the net', null, 30000),
    ('paying more than the net', '400', 40000),
  ]) {
    appTest(
      '$title closes what each owes the other',
      seed: _data([_lent('a', 50000, 1), _borrowed(20000)]),
      location: '/people/ali',
      body: (tester, app) async {
        final data = await settle(tester, app, amount: amount);

        final position = PeopleLedger.forKey(data, 'ali')!;
        expect(position.owedToYouMinor, 0);
        expect(position.youOweMinor, 0);
        expect(data.txns.last.amountMinor, cash);
        // Only the cash moves: 10,000 − 500 lent + what came back.
        expect(Balances.accountBalanceMinor(data, 'cash'), 950000 + cash);
        expect(find.text('Settle up'), findsNothing);
      },
    );
  }

  appTest(
    'a part payment of the net leaves both sides to be settled',
    seed: _data([_lent('a', 50000, 1), _borrowed(20000)]),
    location: '/people/ali',
    body: (tester, app) async {
      final data = await settle(tester, app, amount: '100');

      final position = PeopleLedger.forKey(data, 'ali')!;
      expect(position.owedToYouMinor, 40000);
      expect(position.youOweMinor, 20000);
    },
  );

  appTest(
    'debts that cancel out are closed without any money moving, and the '
    'record stays editable',
    seed: _data([_lent('a', 20000, 1), _borrowed(20000)]),
    location: '/people/ali',
    body: (tester, app) async {
      final data = await settle(tester, app);

      final settlement = data.txns.last;
      expect(settlement.amountMinor, 0);
      expect(PeopleLedger.forKey(data, 'ali')!.isClear, isTrue);
      expect(Balances.accountBalanceMinor(data, 'cash'), 980000);

      await app.open('/txn/${settlement.id}');
      await tester.enterText(field('Note (optional)'), 'Squared up');
      await tapAndSettle(tester, find.text('Save'));
      final saved = (await app.stored()).txns.last;
      expect(saved.note, 'Squared up');
      expect(saved.offsetMinor, 20000);
    },
  );

  test('an offset never clears more than both sides still have open', () {
    final settlement = PeopleLedger.settlementTxn(
      id: 'net',
      person: 'Ali',
      personId: 'ali',
      kind: DebtKind.owedToYou,
      amountMinor: 30000,
      offsetMinor: 20000,
      accountId: 'cash',
      date: DateTime(2026, 4, 1),
      createdAt: _created,
    );
    // The bill Ali paid has since been deleted: only the cash counts.
    final data = _data([_lent('a', 50000, 1), settlement]);

    expect(PeopleLedger.forKey(data, 'ali')!.owedToYouMinor, 20000);
  });

  test('a stored net settlement without an offset keeps its balances', () {
    final settlement = PeopleLedger.settlementTxn(
      id: 'old',
      person: 'Ali',
      personId: 'ali',
      kind: DebtKind.owedToYou,
      amountMinor: 30000,
      accountId: 'cash',
      date: DateTime(2026, 4, 1),
      createdAt: _created,
    ).toJson();
    expect(settlement.containsKey('offsetMinor'), isFalse);

    final position = PeopleLedger.forKey(
      _data([_lent('a', 50000, 1), _borrowed(20000), Txn.fromJson(settlement)]),
      'ali',
    )!;

    expect(position.owedToYouMinor, 20000);
    expect(position.youOweMinor, 20000);
  });

  test('changing currency rescales the offset with the amounts', () {
    final data = _data([_lent('a', 20000, 1).copyWith(offsetMinor: 20000)]);

    final after = CurrencyChange(data, Currencies.byCode('JPY')).after;

    expect(after.txns.single.offsetMinor, 200);
  });
}
