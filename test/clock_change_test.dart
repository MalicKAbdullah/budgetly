import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/calendar_days.dart';
import 'package:budgetly/src/core/logic/dashboard_summary.dart';
import 'package:budgetly/src/core/logic/flow.dart';
import 'package:budgetly/src/core/logic/recurring.dart';
import 'package:budgetly/src/core/models/period_filter.dart';
import 'package:budgetly/src/core/models/recurring_template.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/time_zone.dart';

/// In London the clocks go forward on 29 March 2026 and back on 25 October.
void main() {
  useTimeZone('Europe/London');

  test('the zone under test does change its clocks', () {
    expect(
      DateTime(2026, 3, 30).difference(DateTime(2026, 3, 29)),
      const Duration(hours: 23),
    );
  });

  test('a weekly schedule stays on its weekday when clocks go back', () {
    final template = RecurringTemplate(
      id: 'w',
      type: TxnType.expense,
      amountMinor: 100,
      accountId: 'a',
      interval: RecurringInterval.weekly,
      nextRunDate: DateTime(2026, 10, 20),
      createdAt: DateTime(2026),
    );

    expect(
      RecurringMaterializer.advance(template, template.nextRunDate),
      DateTime(2026, 10, 27),
    );
  });

  test('days are counted by the calendar across both changes', () {
    expect(
      calendarDaysBetween(DateTime(2026, 3, 29), DateTime(2026, 3, 30)),
      1,
    );
    expect(
      calendarDaysBetween(DateTime(2026, 10, 24), DateTime(2026, 10, 27)),
      3,
    );
  });

  test('the spending chart has one bar per day when clocks go back', () {
    final bars = DashboardFlow.spendBuckets(
      const AppData(currency: Currencies.pkr),
      DateTime(2026, 10, 23),
      DateTime(2026, 10, 28),
    );

    expect(bars.map((b) => b.label), ['23', '24', '25', '26', '27', '28']);
  });

  test('the dashboard week names each day once when clocks go back', () {
    final summary = DashboardSummary.compute(
      const AppData(currency: Currencies.pkr),
      PeriodFilter.range(DateTime(2026, 10, 1), DateTime(2026, 10, 31)),
      DateTime(2026, 10, 28),
    );

    expect(summary.weekDays, [
      for (var day = 22; day <= 28; day++) DateTime(2026, 10, day),
    ]);
  });
}
