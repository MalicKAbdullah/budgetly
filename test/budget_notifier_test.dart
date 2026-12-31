import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/models/category.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/features/notifications/budget_notifier.dart';
import 'package:core_notify/core_notify.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory.dart';

final class _Notify implements INotify {
  bool permitted = true;
  final List<NotifyRequest> shown = <NotifyRequest>[];

  @override
  Future<bool> isPermitted() async => permitted;

  @override
  Future<void> show(NotifyRequest request) async => shown.add(request);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppData _spent(int minor, {DateTime? on}) => AppData(
  currency: Currencies.pkr,
  categories: [
    Category(
      id: 'food',
      name: 'Food',
      monthlyBudgetMinor: 100000,
      createdAt: DateTime(2026),
    ),
  ],
  txns: [
    Txn(
      id: 't',
      type: TxnType.expense,
      amountMinor: minor,
      date: on ?? DateTime(2026, 7, 2),
      accountId: 'cash',
      categoryId: 'food',
      createdAt: DateTime(2026),
    ),
  ],
);

void main() {
  late _Notify notify;
  late BudgetNotifier notifier;
  final july = DateTime(2026, 7, 15);

  setUp(() {
    notify = _Notify();
    notifier = BudgetNotifier(notify: notify, storage: MemorySecureStorage());
  });

  test('warns once at 80% and once more when the budget is passed', () async {
    await notifier.checkOnOpen(_spent(79999), july);
    expect(notify.shown, isEmpty);

    await notifier.checkOnOpen(_spent(80000), july);
    await notifier.checkOnOpen(_spent(90000), july);
    await notifier.checkOnOpen(_spent(100001), july);
    await notifier.checkOnOpen(_spent(150000), july);

    expect(notify.shown.map((n) => n.title), [
      'Food: 80% of budget used',
      'Food: over budget',
    ]);
    expect(notify.shown.first.body, 'Rs 800 of Rs 1,000 this month.');
  });

  test('a new month recaps the one that ended, once', () async {
    await notifier.checkOnOpen(_spent(0), july);

    final august = DateTime(2026, 8, 1);
    await notifier.checkOnOpen(_spent(123400), august);
    await notifier.checkOnOpen(_spent(123400), august);

    expect(notify.shown.single.title, 'Last month in review');
    expect(notify.shown.single.body, 'Spent Rs 1,234 · earned Rs 0.');
  });

  test('a budget passed last month warns again this month', () async {
    await notifier.checkOnOpen(_spent(90000), july);
    notify.shown.clear();

    final august = DateTime(2026, 8, 1);
    await notifier.checkOnOpen(_spent(90000, on: august), august);

    expect(
      notify.shown.map((n) => n.title),
      contains('Food: 80% of budget used'),
    );
  });

  test('without permission nothing is shown or marked as sent', () async {
    notify.permitted = false;
    await notifier.checkOnOpen(_spent(90000), july);
    expect(notify.shown, isEmpty);

    notify.permitted = true;
    await notifier.checkOnOpen(_spent(90000), july);
    expect(notify.shown, hasLength(1));
  });
}
