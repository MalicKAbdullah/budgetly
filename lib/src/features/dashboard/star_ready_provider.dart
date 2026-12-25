import 'package:budgetly/src/core/logic/flow.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/features/dashboard/widgets/home_hero.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether, on the calendar day [today], Budgetly is in real use and Home asks
/// for nothing. Real use is transactions recorded on more than one day, one of
/// them this month. Nothing is asked for when no captured alert waits, no
/// budget needs watching, the month is within budget, savings are untouched and
/// no update banner shows. False while any of that is still being read.
final starReadyProvider = Provider.autoDispose.family<bool, DateTime>((
  ref,
  today,
) {
  final data = ref.watch(appDataProvider).valueOrNull;
  final update = ref.watch(updateCheckProvider);
  final updateDismissed = ref.watch(updateDismissedProvider);
  if (data == null) return false;

  final recordedDays = {
    for (final t in data.txns) DashboardFlow.dayKey(t.createdAt),
  };
  final recordedThisMonth = data.txns.any(
    (t) => t.createdAt.year == today.year && t.createdAt.month == today.month,
  );
  final summary = ref.watch(dashboardSummaryProvider(today));
  final overBudget =
      summary.monthlyBudgetMinor > 0 &&
      summary.monthSpentMinor > summary.monthlyBudgetMinor;

  return recordedDays.length > 1 &&
      recordedThisMonth &&
      ref.watch(pendingNoticesProvider).isEmpty &&
      BudgetPair.atRisk(summary.budgetRows, today).isEmpty &&
      !overBudget &&
      !summary.savings.isDipping &&
      // While the check is still out, its banner may yet take the place.
      !update.isLoading &&
      (update.valueOrNull == null || updateDismissed);
});
