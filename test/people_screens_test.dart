import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/people.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/person.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/models/txn_split.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/widgets/txn_tile.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_harness.dart';

final _created = DateTime(2026, 1, 1);

Txn _shared(String id, {required List<TxnSplit> splits, int payable = 0}) {
  final total = splits.fold(0, (s, x) => s + x.amountMinor);
  return Txn(
    id: id,
    type: TxnType.expense,
    amountMinor: payable > 0 ? 0 : total,
    date: DateTime(2026, 3, 1),
    accountId: 'cash',
    reimbursableMinor: payable > 0 ? 0 : total,
    payableMinor: payable,
    counterparty: splits.single.personId == 'ali' ? 'Ali' : 'Sara',
    splits: splits,
    createdAt: _created,
  );
}

AppData _data() => AppData(
  currency: Currencies.pkr,
  accounts: [
    Account(
      id: 'cash',
      name: 'Cash',
      type: AccountType.cash,
      createdAt: _created,
    ),
  ],
  people: const [
    Person(id: 'ali', name: 'Ali'),
    Person(id: 'sara', name: 'Sara'),
    Person(id: 'zed', name: 'Zed'),
  ],
  txns: [
    _shared('a', splits: const [TxnSplit(personId: 'ali', amountMinor: 70000)]),
    _shared(
      's',
      payable: 25000,
      splits: const [TxnSplit(personId: 'sara', amountMinor: 25000)],
    ),
  ],
);

void main() {
  Future<void> typeName(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(TextField), name);
    await tapAndSettle(tester, find.text('Save').last);
  }

  Future<void> manage(WidgetTester tester, String person, String action) async {
    await tester.longPress(find.text(person));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text(action));
  }

  appTest(
    'the totals add what is owed to you and what you owe',
    seed: _data(),
    location: '/people',
    body: (tester, app) async {
      expect(find.text('Net owed to you'), findsOneWidget);
      // 700 owed to you, 250 owed by you, 450 net.
      expect(figure(45000), findsOneWidget);
      expect(figure(70000), findsNWidgets(2));
      expect(figure(25000), findsNWidgets(2));
      expect(find.text('Across 2 people'), findsOneWidget);
      expect(find.text('Settled up'), findsOneWidget);
    },
  );

  appTest(
    'tapping a person opens what is open with them',
    seed: _data(),
    location: '/people',
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Sara'));
      expect(find.text('You owe Sara'), findsOneWidget);
    },
  );

  appTest(
    'adding an existing name in another case does not add a second person',
    seed: _data(),
    location: '/people',
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Add person'));
      await typeName(tester, '  ali ');

      expect(find.text('Ali is already on your list.'), findsOneWidget);
      expect((await app.stored()).people, hasLength(3));
    },
  );

  appTest(
    'a new person is stored trimmed and listed',
    seed: _data(),
    location: '/people',
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Add person'));
      await typeName(tester, ' Omar ');

      expect((await app.stored()).people.last.name, 'Omar');
      expect(find.text('Omar'), findsOneWidget);
    },
  );

  appTest(
    'renaming updates the person and the name on their transactions',
    seed: _data(),
    location: '/people',
    body: (tester, app) async {
      await manage(tester, 'Ali', 'Rename Ali');
      await typeName(tester, 'Ali Khan');

      final data = await app.stored();
      expect(data.personById('ali')!.name, 'Ali Khan');
      expect(data.txnById('a')!.counterparty, 'Ali Khan');
      expect(data.txnById('a')!.splits.single.amountMinor, 70000);
      expect(find.text('Ali Khan'), findsOneWidget);
    },
  );

  appTest(
    'renaming also renames the settlements recorded with that person',
    seed: _data(),
    location: '/people/ali',
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Settle up'));
      await tapAndSettle(tester, find.text('Record settlement'));
      await tapAndSettle(tester, find.byTooltip('Rename'));
      await typeName(tester, 'Ali Khan');

      final settlement = (await app.stored()).txns.last;
      expect(settlement.settlement, isTrue);
      expect(settlement.counterparty, 'Ali Khan');
    },
  );

  appTest(
    'renaming onto somebody else is refused',
    seed: _data(),
    location: '/people/ali',
    body: (tester, app) async {
      await tapAndSettle(tester, find.byTooltip('Rename'));
      await typeName(tester, 'sara');

      expect(find.text('Sara is already on your list.'), findsOneWidget);
      expect((await app.stored()).personById('ali')!.name, 'Ali');
    },
  );

  appTest(
    'a person on a transaction cannot be deleted',
    seed: _data(),
    location: '/people',
    body: (tester, app) async {
      await manage(tester, 'Ali', 'Delete');

      expect(find.textContaining('Ali is on 1 transaction.'), findsOneWidget);
      expect((await app.stored()).people, hasLength(3));
    },
  );

  appTest(
    'an unused person is deleted only after confirming',
    seed: _data(),
    location: '/people',
    body: (tester, app) async {
      await manage(tester, 'Zed', 'Delete');
      await tapAndSettle(tester, find.text('Cancel'));
      expect((await app.stored()).people, hasLength(3));

      await manage(tester, 'Zed', 'Delete');
      await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Delete'));

      expect((await app.stored()).people.map((p) => p.id), ['ali', 'sara']);
    },
  );

  final long = _data().copyWith(
    txns: [
      for (var i = 0; i < 300; i++)
        _shared(
          'd$i',
          splits: const [TxnSplit(personId: 'ali', amountMinor: 1000)],
        ),
      for (var i = 0; i < 300; i++)
        PeopleLedger.settlementTxn(
          id: 's$i',
          person: 'Ali',
          personId: 'ali',
          kind: DebtKind.owedToYou,
          amountMinor: 1,
          accountId: 'cash',
          date: DateTime(2026, 4, 1),
          createdAt: _created,
        ),
    ],
  );

  appTest(
    'a long history with one person builds only the rows near the screen',
    seed: long,
    location: '/people/ali',
    body: (tester, app) async {
      expect(find.byType(AppListRow).evaluate().length, lessThan(60));
      expect(find.byType(TxnTile), findsNothing);

      await tester.scrollUntilVisible(
        find.textContaining('A settlement clears the oldest debt'),
        3000,
        scrollable: find.byType(Scrollable).last,
        maxScrolls: 100,
      );
      expect(find.byType(TxnTile).evaluate().length, inExclusiveRange(0, 60));
    },
  );
}
