import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/recurring.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/category.dart';
import 'package:budgetly/src/core/models/recurring_template.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/app_harness.dart';

final _created = DateTime(2026, 1, 1);
final _now = DateTime(2026, 7, 15, 12);
DateTime _clock() => _now;

Account _account(String id, String name) =>
    Account(id: id, name: name, type: AccountType.bank, createdAt: _created);

/// Set for the 31st, currently showing February's last day.
final _monthEnd = RecurringTemplate(
  id: 'rent',
  type: TxnType.expense,
  amountMinor: 3000000,
  accountId: 'bank',
  note: 'Rent',
  interval: RecurringInterval.monthly,
  nextRunDate: DateTime(2027, 2, 28),
  dayOfMonth: 31,
  createdAt: _created,
);

RecurringTemplate _template(
  String id, {
  String note = 'Rent',
  TxnType type = TxnType.expense,
  int amountMinor = 3000000,
  RecurringInterval interval = RecurringInterval.monthly,
  DateTime? next,
  bool active = true,
}) => RecurringTemplate(
  id: id,
  type: type,
  amountMinor: amountMinor,
  accountId: 'bank',
  note: note,
  interval: interval,
  nextRunDate: next ?? DateTime(2026, 8, 1),
  active: active,
  createdAt: _created,
);

AppData _data([List<RecurringTemplate> templates = const []]) => AppData(
  currency: Currencies.pkr,
  accounts: [_account('bank', 'Meezan'), _account('cash', 'Wallet')],
  categories: [Category(id: 'home', name: 'Housing', createdAt: _created)],
  recurringTemplates: templates,
);

void main() {
  Future<void> choose(WidgetTester tester, String label, String option) async {
    await tapAndSettle(
      tester,
      find.ancestor(
        of: find.text(label),
        matching: find.byType(DropdownButtonFormField<String>),
      ),
    );
    await tapAndSettle(tester, find.text(option).last);
  }

  appTest(
    'a new schedule due today posts one transaction and waits a month',
    seed: _data(),
    location: '/recurring/new',
    body: (tester, app) async {
      await tester.enterText(field('Amount'), '1,250.50');
      await tapAndSettle(tester, find.text('Save'));

      final data = await app.stored();
      final txn = data.txns.single;
      expect(txn.amountMinor, 125050);
      expect(txn.type, TxnType.expense);
      expect(txn.accountId, 'bank');
      final template = data.recurringTemplates.single;
      expect(template.interval, RecurringInterval.monthly);
      expect(template.nextRunDate.isAfter(txn.date), isTrue);
      final next = template.nextRunDate;
      expect((next.year - txn.date.year) * 12 + next.month - txn.date.month, 1);
    },
  );

  appTest(
    'a zero amount is refused and nothing is scheduled',
    seed: _data(),
    location: '/recurring/new',
    body: (tester, app) async {
      await tester.enterText(field('Amount'), '0');
      await tapAndSettle(tester, find.text('Save'));

      expect(find.text('Enter a valid amount.'), findsOneWidget);
      final data = await app.stored();
      expect(data.recurringTemplates, isEmpty);
      expect(data.txns, isEmpty);
    },
  );

  appTest(
    'a transfer needs a different destination account',
    seed: _data(),
    location: '/recurring/new',
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Transfer'));
      await tester.enterText(field('Amount'), '500');
      await tapAndSettle(tester, find.text('Save'));
      expect(
        find.text('Choose a different destination account.'),
        findsOneWidget,
      );

      await choose(tester, 'To account', 'Wallet');
      await tapAndSettle(tester, find.text('Save'));

      final data = await app.stored();
      expect(data.recurringTemplates.single.toAccountId, 'cash');
      expect(data.txns.single.toAccountId, 'cash');
      expect(data.txns.single.amountMinor, 50000);
    },
  );

  appTest(
    'editing the amount keeps the next run date and posts nothing',
    seed: _data([_template('rent')]),
    location: '/recurring/rent',
    now: _clock,
    body: (tester, app) async {
      await tester.enterText(field('Amount'), '32000');
      await tapAndSettle(tester, find.text('Save'));

      final data = await app.stored();
      final template = data.recurringTemplates.single;
      expect(template.id, 'rent');
      expect(template.amountMinor, 3200000);
      expect(template.nextRunDate, DateTime(2026, 8, 1));
      expect(template.createdAt, _created);
      expect(data.txns, isEmpty);
    },
  );

  appTest(
    'editing a paused schedule leaves it paused',
    seed: _data([_template('rent', active: false, next: DateTime(2026, 3, 1))]),
    location: '/recurring/rent',
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Save'));

      final data = await app.stored();
      expect(data.recurringTemplates.single.active, isFalse);
      expect(data.txns, isEmpty);
    },
  );

  appTest(
    'deleting from the editor removes only that schedule',
    seed: _data([_template('rent'), _template('gym', note: 'Gym')]),
    location: '/recurring/rent',
    body: (tester, app) async {
      await tapAndSettle(tester, find.byTooltip('Delete'));

      expect((await app.stored()).recurringTemplates.single.id, 'gym');
    },
  );

  appTest(
    'the monthly total converts weekly and yearly schedules and ignores '
    'paused ones',
    seed: _data([
      _template('a', amountMinor: 100000),
      _template(
        'b',
        note: 'Cleaner',
        amountMinor: 120000,
        interval: RecurringInterval.weekly,
      ),
      _template(
        'c',
        note: 'Insurance',
        amountMinor: 2400000,
        interval: RecurringInterval.yearly,
      ),
      _template('d', note: 'Gym', amountMinor: 999900, active: false),
      _template(
        'e',
        note: 'Salary',
        type: TxnType.income,
        amountMinor: 15000000,
      ),
    ]),
    location: '/recurring',
    body: (tester, app) async {
      // 1,000 + 1,200 × 52 / 12 (5,200) + 24,000 / 12 (2,000) = 8,200.
      expect(figure(820000), findsOneWidget);
      expect(find.text('Rs 150,000'), findsOneWidget);
      expect(find.text('1 paused'), findsOneWidget);
    },
  );

  appTest(
    'switching a schedule off and on again skips what came due while paused',
    seed: _data([_template('rent', next: DateTime(2026, 8, 1))]),
    location: '/recurring',
    now: _clock,
    body: (tester, app) async {
      await tapAndSettle(tester, find.byType(Switch));
      expect((await app.stored()).recurringTemplates.single.active, isFalse);
      expect(find.text('Monthly · paused'), findsOneWidget);

      await tapAndSettle(tester, find.byType(Switch));
      final data = await app.stored();
      expect(data.recurringTemplates.single.active, isTrue);
      expect(data.recurringTemplates.single.nextRunDate, DateTime(2026, 8, 1));
      expect(data.txns, isEmpty);
    },
  );

  appTest(
    'resuming an overdue schedule moves it to the next date ahead',
    seed: _data([_template('rent', active: false, next: DateTime(2026, 3, 1))]),
    location: '/recurring',
    now: _clock,
    body: (tester, app) async {
      await tapAndSettle(tester, find.byType(Switch));

      final data = await app.stored();
      expect(data.recurringTemplates.single.nextRunDate, DateTime(2026, 8, 1));
      expect(data.txns, isEmpty);
      expect(find.text('Monthly · next Aug 1, 2026'), findsOneWidget);
    },
  );

  appTest(
    'long-pressing a schedule deletes it, and no other, only once confirmed',
    seed: _data([_template('rent'), _template('gym', note: 'Gym')]),
    location: '/recurring',
    body: (tester, app) async {
      Future<void> hold() async {
        await tester.longPress(find.text('Gym'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Gym?'), findsOneWidget);
      }

      await hold();
      await tapAndSettle(tester, find.text('Cancel'));
      expect((await app.stored()).recurringTemplates, hasLength(2));

      await hold();
      await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Delete'));

      expect((await app.stored()).recurringTemplates.single.id, 'rent');
      expect(find.text('Gym'), findsNothing);
    },
  );

  appTest(
    'saving a month-end schedule unchanged keeps it on the last day',
    seed: _data([_monthEnd]),
    location: '/recurring/rent',
    now: _clock,
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Starts / next run'));
      await tapAndSettle(tester, find.text('OK'));
      await tapAndSettle(tester, find.text('Save'));

      final template = (await app.stored()).recurringTemplates.single;
      expect(template.dayOfMonth, 31);
      expect(
        RecurringMaterializer.advance(template, template.nextRunDate),
        DateTime(2027, 3, 31),
      );
    },
  );

  appTest(
    'picking another start date moves the schedule to that day of the month',
    seed: _data([_monthEnd]),
    location: '/recurring/rent',
    now: _clock,
    body: (tester, app) async {
      await tapAndSettle(tester, find.text('Starts / next run'));
      await tapAndSettle(tester, find.text('15'));
      await tapAndSettle(tester, find.text('OK'));
      await tapAndSettle(tester, find.text('Save'));

      final template = (await app.stored()).recurringTemplates.single;
      expect(template.nextRunDate, DateTime(2027, 2, 15));
      expect(template.dayOfMonth, 15);
    },
  );

  appTest(
    'editing a schedule keeps the savings it sets aside',
    seed: _data([_template('pay').copyWith(savingsEffectMinor: 500000)]),
    location: '/recurring/pay',
    now: _clock,
    body: (tester, app) async {
      await tester.enterText(field('Amount'), '31000');
      await tapAndSettle(tester, find.text('Save'));

      final template = (await app.stored()).recurringTemplates.single;
      expect(template.amountMinor, 3100000);
      expect(template.savingsEffectMinor, 500000);
    },
  );

  appTest(
    'a schedule whose category was deleted can still be edited and saved',
    seed: _data([_template('rent').copyWith(categoryId: 'gone')]),
    location: '/recurring/rent',
    now: _clock,
    body: (tester, app) async {
      expect(tester.takeException(), isNull);
      expect(find.text('Uncategorized'), findsOneWidget);
      await tapAndSettle(tester, find.text('Save'));

      expect((await app.stored()).recurringTemplates.single.categoryId, isNull);
    },
  );

  appTest(
    'resuming a weekly schedule after years lands on its next date ahead',
    seed: _data([
      _template(
        'gym',
        note: 'Gym',
        interval: RecurringInterval.weekly,
        active: false,
        next: DateTime(2023, 7, 5),
      ),
    ]),
    location: '/recurring',
    now: _clock,
    body: (tester, app) async {
      await tapAndSettle(tester, find.byType(Switch));

      final data = await app.stored();
      // Wednesdays: the first one after Wednesday noon, 15 July 2026.
      expect(data.recurringTemplates.single.nextRunDate, DateTime(2026, 7, 22));
      expect(data.txns, isEmpty);
    },
  );

  appTest(
    'deleting an account takes its schedules and keeps the others',
    seed: _data([
      _template('rent'),
      _template('pocket').copyWith(accountId: 'cash'),
      _template(
        'atm',
        type: TxnType.transfer,
      ).copyWith(accountId: 'cash', toAccountId: 'bank'),
    ]),
    location: '/accounts',
    now: _clock,
    body: (tester, app) async {
      await tester.longPress(find.text('Meezan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('recurring ones that use it'), findsOneWidget);
      await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Delete'));

      expect((await app.stored()).recurringTemplates.single.id, 'pocket');
    },
  );

  appTest(
    'a schedule left behind by a deleted account stops posting, and what it '
    'already posted stays',
    seed:
        _data([
          _template(
            'orphan',
            next: DateTime(2026, 7, 1),
          ).copyWith(accountId: 'gone'),
          _template('rent', next: DateTime(2026, 7, 1)),
        ]).copyWith(
          txns: [
            Txn(
              id: 'posted',
              type: TxnType.expense,
              amountMinor: 3000000,
              date: DateTime(2026, 6, 1),
              accountId: 'gone',
              createdAt: _created,
            ),
          ],
        ),
    location: '/recurring',
    now: _clock,
    body: (tester, app) async {
      final data = await app.stored();
      expect(data.recurringTemplates.single.id, 'rent');
      expect(data.txns.map((t) => t.accountId), ['gone', 'bank']);
    },
  );

  test('a monthly schedule keeps its day through shorter months', () {
    var template = _template('rent', next: DateTime(2027, 1, 31));
    final runs = <DateTime>[];
    for (var date = template.nextRunDate; runs.length < 4;) {
      date = RecurringMaterializer.advance(template, date);
      runs.add(date);
      // Every run is stored and read back, as it is between two openings.
      template = RecurringTemplate.fromJson(
        template.copyWith(nextRunDate: date).toJson(),
      );
    }

    expect(runs, [
      DateTime(2027, 2, 28),
      DateTime(2027, 3, 31),
      DateTime(2027, 4, 30),
      DateTime(2027, 5, 31),
    ]);
  });

  test('a yearly schedule returns to 29 February in a leap year', () {
    final template = _template(
      'sub',
      interval: RecurringInterval.yearly,
      next: DateTime(2028, 2, 29),
    );
    var date = template.nextRunDate;
    for (var year = 2029; year <= 2032; year++) {
      date = RecurringMaterializer.advance(template, date);
    }
    expect(date, DateTime(2032, 2, 29));
  });

  test('a stored schedule with no day of the month goes by its next run', () {
    final json = _template('rent', next: DateTime(2027, 2, 28)).toJson()
      ..remove('dayOfMonth');

    final template = RecurringTemplate.fromJson(json);

    expect(template.dayOfMonth, 28);
    expect(
      RecurringMaterializer.advance(template, template.nextRunDate),
      DateTime(2027, 3, 28),
    );
  });
}
