import 'package:flutter/foundation.dart' show immutable;
import 'package:budgetly/src/core/logic/calendar_days.dart';
import 'package:budgetly/src/core/models/recurring_template.dart';
import 'package:budgetly/src/core/models/txn.dart';

@immutable
final class RecurringRunResult {
  const RecurringRunResult({
    required this.newTxns,
    required this.updatedTemplates,
  });

  final List<Txn> newTxns;
  final List<RecurringTemplate> updatedTemplates;

  bool get hasChanges => newTxns.isNotEmpty;
}

/// Turns due recurring templates into real transactions (with catch-up), and
/// advances each template's next run date. Pure — [now] and [newId] are
/// injected so it is deterministic in tests.
abstract final class RecurringMaterializer {
  static const int maxCatchUpPerTemplate = 60;

  /// The run of [t] that follows the one on [from].
  static DateTime advance(RecurringTemplate t, DateTime from) =>
      switch (t.interval) {
        RecurringInterval.weekly => addDays(from, 7),
        RecurringInterval.monthly => _addMonths(from, 1, t.dayOfMonth),
        RecurringInterval.yearly => _addMonths(from, 12, t.dayOfMonth),
      };

  /// The first run of [t] after [now], starting from its stored next run.
  static DateTime firstRunAfter(RecurringTemplate t, DateTime now) {
    var next = t.nextRunDate;
    while (!next.isAfter(now)) {
      next = advance(t, next);
    }
    return next;
  }

  static DateTime _addMonths(DateTime d, int months, int dayOfMonth) {
    final total = d.month - 1 + months;
    final year = d.year + total ~/ 12;
    final month = total % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = dayOfMonth > lastDay ? lastDay : dayOfMonth;
    return DateTime(year, month, day, d.hour, d.minute);
  }

  static RecurringRunResult run({
    required List<RecurringTemplate> templates,
    required DateTime now,
    required String Function() newId,
  }) {
    final newTxns = <Txn>[];
    final updated = <RecurringTemplate>[];
    for (final t in templates) {
      if (!t.active) {
        updated.add(t);
        continue;
      }
      var next = t.nextRunDate;
      var guard = 0;
      while (!next.isAfter(now) && guard < maxCatchUpPerTemplate) {
        newTxns.add(
          Txn(
            id: newId(),
            type: t.type,
            amountMinor: t.amountMinor,
            date: next,
            accountId: t.accountId,
            toAccountId: t.toAccountId,
            categoryId: t.categoryId,
            note: t.note,
            // The template's earmark becomes each occurrence's own override,
            // so a salary reserves its set amount without salary having to
            // live in a savings category.
            savingsEffectMinor: t.savingsEffectMinor,
            createdAt: now,
          ),
        );
        next = advance(t, next);
        guard++;
      }
      updated.add(t.copyWith(nextRunDate: next));
    }
    return RecurringRunResult(newTxns: newTxns, updatedTemplates: updated);
  }
}
