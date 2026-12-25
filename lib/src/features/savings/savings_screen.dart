import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/people.dart';
import 'package:budgetly/src/core/logic/savings.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/widgets/money_text.dart';
import 'package:budgetly/src/core/widgets/period_filter_bar.dart';
import 'package:budgetly/src/features/savings/savings_target_screen.dart';
import 'package:budgetly/src/features/savings/widgets/savings_view.dart';

/// Savings is a line the owner draws, not a pot they fill. This screen answers
/// one question — how much is free to spend — and lets them decide which money
/// they have lent out still counts as theirs.
class SavingsScreen extends ConsumerWidget {
  const SavingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Savings'),
        actions: [
          IconButton(
            tooltip: 'Savings target',
            icon: const Icon(Icons.flag_outlined),
            onPressed: () => _editTarget(context, ref),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load data:\n$e')),
        data: (data) => _Body(data: data),
      ),
    );
  }

  Future<void> _editTarget(BuildContext context, WidgetRef ref) async {
    final data = ref.read(appDataProvider).valueOrNull;
    if (data == null) return;
    final target = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SavingsTargetScreen(
          initialMinor: data.savingsTargetMinor,
          currency: data.currency,
        ),
      ),
    );
    if (target == null) return;
    await ref.read(appDataProvider.notifier).setSavingsTarget(target);
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.data});
  final AppData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final currency = data.currency;
    final filter = ref.watch(periodFilterProvider);
    final (start, end) = filter.resolve(now);
    final p = Savings.position(data);
    final window = Savings.period(data, start, end);
    final loans = Savings.openLoansByPerson(data);
    final c = SuiteColors.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.sm,
        AppSpacing.gutter,
        AppSpacing.xxl,
      ),
      children: [
        const PeriodFilterBar(),
        const SizedBox(height: AppSpacing.md),
        VaultCard(
          radius: AppSpacing.radiusXl,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.hasTarget ? 'Free to spend' : 'Holding',
                style: AppTextStyles.label.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: AppSpacing.smd),
              AmountText(
                p.hasTarget ? p.freeToSpendMinor : p.positionMinor,
                currency: currency,
                style: AppTextStyles.display,
                color: p.isDipping ? c.warning : null,
              ),
              const SizedBox(height: AppSpacing.mdl),
              SavingsProgress(position: p, currency: currency),
              if (p.isDipping) ...[
                const SizedBox(height: AppSpacing.smd),
                SavingsDipWarning(
                  shortfallMinor: -p.freeToSpendMinor,
                  currency: currency,
                ),
              ],
              const SizedBox(height: AppSpacing.mdl),
              Divider(height: 1, color: c.hairline),
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: StatTile(
                      label: 'Holding',
                      value: Money.format(p.positionMinor, currency),
                      caption: p.countedReceivablesMinor > 0
                          ? 'incl. ${Money.format(p.countedReceivablesMinor, currency)} lent'
                          : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: StatTile(
                      label: 'Target',
                      value: p.hasTarget
                          ? Money.format(p.targetMinor, currency)
                          : 'Not set',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.smd),
        _PeriodCard(
          window: window,
          label: filter.label(now),
          currency: currency,
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeader(
          title: 'Money lent out',
          subtitle: loans.isEmpty
              ? null
              : 'Counted ${Money.format(p.countedReceivablesMinor, currency)} · '
                    'not counted '
                    '${Money.format(p.uncountedReceivablesMinor, currency)}. '
                    'Switch one on when you are only passing it through '
                    'for someone.',
        ),
        if (loans.isEmpty)
          const VaultCard(
            child: AppEmptyState(
              compact: true,
              icon: Icons.handshake_outlined,
              title: 'Nothing lent out',
              message:
                  'Nothing is owed to you right now. When you front money for '
                  'someone it appears here, and you choose whether it still '
                  'counts as yours.',
            ),
          )
        else
          RowGroup(
            separatorIndent: 0,
            children: [
              for (final person in loans)
                _PersonLoans(
                  person: person,
                  currency: currency,
                  onSetAll: (v) => ref
                      .read(appDataProvider.notifier)
                      .setReceivablesCountAsSavings(person.txnIds, v),
                  onSetOne: (loan, v) => ref
                      .read(appDataProvider.notifier)
                      .setReceivableCountsAsSavings(loan.txn.id, v),
                  onOpen: (loan) => context.push('/txn/${loan.txn.id}'),
                ),
            ],
          ),
      ],
    );
  }
}

/// Carry-over, movement and closing position for the selected window. This is
/// what makes money saved in an earlier month visible: it arrives as
/// "carried in" rather than falling outside the filter.
class _PeriodCard extends StatelessWidget {
  const _PeriodCard({
    required this.window,
    required this.label,
    required this.currency,
  });

  final SavingsPeriod window;
  final String label;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final up = window.changeMinor >= 0;
    return VaultCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.label.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StatTile(
                  label: 'Carried in',
                  value: Money.format(window.carriedInMinor, currency),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: StatTile(
                  label: 'Change',
                  value:
                      '${up ? '+' : '−'}'
                      '${Money.format(window.changeMinor.abs(), currency)}',
                  valueColor: up ? c.positive : c.warning,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: StatTile(
                  label: 'At end',
                  value: Money.format(window.closingMinor, currency),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One person's open loans: a header whose checkbox decides for all of them
/// at once (partly filled when they differ), then each loan with its own
/// switch.
class _PersonLoans extends StatelessWidget {
  const _PersonLoans({
    required this.person,
    required this.currency,
    required this.onSetAll,
    required this.onSetOne,
    required this.onOpen,
  });

  final PersonLoans person;
  final Currency currency;
  final ValueChanged<bool> onSetAll;
  final void Function(DebtEntry loan, bool counts) onSetOne;
  final ValueChanged<DebtEntry> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final n = person.entries.length;
    return Column(
      children: [
        AppListRow(
          leading: IconBadge(
            monogram: person.name.characters.first.toUpperCase(),
          ),
          title: person.name,
          subtitle: n == 1 ? '1 loan' : '$n loans',
          trailing: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: AmountText(
              person.outstandingMinor,
              currency: currency,
              style: AppTextStyles.number,
              alignment: AlignmentDirectional.centerEnd,
            ),
          ),
        ),
        CheckboxListTile(
          dense: true,
          tristate: true,
          controlAffinity: ListTileControlAffinity.trailing,
          contentPadding: const EdgeInsets.only(left: 68, right: AppSpacing.md),
          title: Text(
            'All count as my money',
            style: AppTextStyles.bodyMedium.copyWith(color: c.textSecondary),
          ),
          value: person.counts,
          // A mixed set is completed rather than cleared.
          onChanged: (_) => onSetAll(person.counts != true),
        ),
        for (final loan in person.entries)
          _LoanRow(
            entry: loan,
            currency: currency,
            onChanged: (v) => onSetOne(loan, v),
            onOpen: () => onOpen(loan),
          ),
      ],
    );
  }
}

/// One open loan, with the switch that decides whether it still counts as the
/// owner's money.
class _LoanRow extends StatelessWidget {
  const _LoanRow({
    required this.entry,
    required this.currency,
    required this.onChanged,
    required this.onOpen,
  });

  final DebtEntry entry;
  final Currency currency;
  final ValueChanged<bool> onChanged;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final counts = entry.txn.receivableCountsAsSavings;
    return Column(
      children: [
        AppListRow(
          onTap: onOpen,
          dense: true,
          title: DateFormat.yMMMd().format(entry.txn.date),
          trailing: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: AmountText(
              entry.outstandingMinor,
              currency: currency,
              style: AppTextStyles.number,
              alignment: AlignmentDirectional.centerEnd,
            ),
          ),
        ),
        SwitchListTile(
          dense: true,
          contentPadding: const EdgeInsets.only(left: 68, right: AppSpacing.md),
          title: Text(
            'Counts as my money',
            style: AppTextStyles.bodyMedium.copyWith(color: c.textSecondary),
          ),
          value: counts,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
