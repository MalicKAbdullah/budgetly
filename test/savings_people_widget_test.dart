import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/person.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/models/txn_split.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/features/savings/savings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'gallery/gallery_support.dart';

void main() {
  final created = DateTime(2026, 1, 1);
  final now = DateTime.now();
  DateTime day(int d) =>
      DateTime(now.year, now.month, 1).add(Duration(days: d));

  Txn lent(String id, String personId, String name, int minor, DateTime d) =>
      Txn(
        id: id,
        type: TxnType.expense,
        amountMinor: minor,
        date: d,
        accountId: 'cash',
        reimbursableMinor: minor,
        counterparty: name,
        splits: [TxnSplit(personId: personId, amountMinor: minor)],
        createdAt: created,
      );

  // Ali owes Rs 100 + Rs 200 over two loans; Sara owes Rs 50.
  final seed = AppData(
    currency: Currencies.pkr,
    accounts: [
      Account(
        id: 'cash',
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 1000000,
        createdAt: created,
      ),
    ],
    people: [
      const Person(id: 'p-ali', name: 'Ali'),
      const Person(id: 'p-sara', name: 'Sara'),
    ],
    txns: [
      lent('a1', 'p-ali', 'Ali', 10000, day(1)),
      lent('a2', 'p-ali', 'Ali', 20000, day(2)),
      lent('s1', 'p-sara', 'Sara', 5000, day(3)),
    ],
  );

  late ProviderContainer container;

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final vault = MemoryVaultFile();
    final storage = MemorySecureStorage();
    List<Override> overrides() => [
      vaultFileProvider.overrideWithValue(vault),
      vaultWorkerProvider.overrideWithValue(<R>(work) async => work()),
      secureStorageProvider.overrideWithValue(storage),
    ];
    final seeding = ProviderContainer(overrides: overrides());
    await seeding.read(budgetlyStoreProvider).save(seed);
    seeding.dispose();
    container = ProviderContainer(overrides: overrides());
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SavingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Set<String> counted() => {
    for (final t in container.read(appDataProvider).requireValue.txns)
      if (t.receivableCountsAsSavings) t.id,
  };

  Future<void> settleSave(WidgetTester tester) async {
    await tester.pumpAndSettle();
    // Let the auto-backup debounce fire so no timer outlives the test.
    await tester.pump(const Duration(seconds: 6));
  }

  /// The person-level checkbox of [name]'s group. Groups are listed newest
  /// loan first: Sara, then Ali.
  Checkbox personBox(WidgetTester tester, int group) =>
      tester.widget<Checkbox>(find.byType(Checkbox).at(group));

  testWidgets('each person has one row, with their loans under it', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(find.text('Ali'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('2 loans'), findsOneWidget);
    expect(find.text('1 loan'), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(find.byType(SwitchListTile), findsNWidgets(3));
    expect(personBox(tester, 0).value, isFalse);
    expect(personBox(tester, 1).value, isFalse);
  });

  testWidgets('the person checkbox selects all of their loans and no one '
      "else's, and the totals follow", (tester) async {
    await pumpScreen(tester);
    expect(find.textContaining('Counted Rs 0'), findsOneWidget);

    // Group 1 is Ali.
    await tester.tap(find.byType(Checkbox).at(1));
    await settleSave(tester);

    expect(counted(), {'a1', 'a2'});
    expect(personBox(tester, 1).value, isTrue);
    expect(personBox(tester, 0).value, isFalse);
    expect(find.textContaining('Counted Rs 300'), findsOneWidget);
    expect(find.textContaining('not counted Rs 50'), findsOneWidget);

    await tester.tap(find.byType(Checkbox).at(1));
    await settleSave(tester);
    expect(counted(), isEmpty);
    expect(find.textContaining('Counted Rs 0'), findsOneWidget);
  });

  testWidgets('choosing one loan leaves the person partly selected, and the '
      'checkbox then completes the set', (tester) async {
    await pumpScreen(tester);

    // Switches are ordered Sara's, then Ali's newest, then Ali's older loan.
    await tester.tap(find.byType(SwitchListTile).at(2));
    await settleSave(tester);

    expect(counted(), {'a1'});
    expect(personBox(tester, 1).value, isNull);
    expect(find.textContaining('Counted Rs 100'), findsOneWidget);

    await tester.tap(find.byType(Checkbox).at(1));
    await settleSave(tester);
    expect(counted(), {'a1', 'a2'});
    expect(personBox(tester, 1).value, isTrue);
    expect(find.textContaining('Counted Rs 300'), findsOneWidget);
  });
}
