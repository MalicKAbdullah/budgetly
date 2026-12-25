import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/balances.dart';
import 'package:budgetly/src/core/money/currency_change.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/features/capture/sms_parser.dart';
import 'package:budgetly/src/features/currency/currency_picker.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings → Currency: pick another one, then confirm what that does.
class CurrencyScreen extends ConsumerWidget {
  const CurrencyScreen({super.key});

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    Currency currency,
  ) async {
    final data = ref.read(appDataProvider).requireValue;
    if (currency == data.currency) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final agreed = await navigator.push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            CurrencyChangeScreen(change: CurrencyChange(data, currency)),
      ),
    );
    if (agreed != true) return;
    try {
      await ref.read(appDataProvider.notifier).changeCurrency(currency);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not change the currency. Nothing was changed.'),
        ),
      );
      return;
    }
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(content: Text('Currency is now ${currency.code}.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appDataProvider).requireValue;
    return Scaffold(
      appBar: AppBar(title: const Text('Currency')),
      body: CurrencyPicker(
        selected: data.currency,
        onSelected: (currency) => _pick(context, ref, currency),
      ),
    );
  }
}

/// States what switching currency does before the owner agrees to it: nothing
/// is converted, and every amount that would be rounded is listed. Pops true
/// on agreement.
class CurrencyChangeScreen extends StatelessWidget {
  const CurrencyChangeScreen({required this.change, super.key});

  final CurrencyChange change;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final AppData before = change.before;
    final AppData after = change.after;
    final from = before.currency;
    final to = after.currency;
    final rounded = change.rounded;
    final waiting = before.pendingNotices.length;
    final sample = Money.format(1250 * from.minorPerUnit, from);
    final relabelled = Money.format(1250 * to.minorPerUnit, to);
    final body = AppTextStyles.body.copyWith(color: c.textPrimary);
    final quiet = AppTextStyles.bodyMedium.copyWith(color: c.textSecondary);

    Widget gap() => const SizedBox(height: AppSpacing.md);
    String move(int was, int now) =>
        '${Money.format(was, from)} → ${Money.format(now, to)}';

    final intro = <Widget>[
      AppBanner(
        kind: BannerKind.warning,
        title: 'Amounts are not converted',
        message:
            'Only the currency changes: $sample becomes $relabelled. No '
            'exchange rate is applied.',
      ),
      if (SmsParser.supports(from)) ...[
        gap(),
        Text(
          'Bank alert capture reads rupee alerts only, so it turns off.'
          '${switch (waiting) {
            0 => '',
            1 => ' The alert waiting for review is kept, and returns if you switch back to ${from.code}.',
            _ => ' The $waiting alerts waiting for review are kept, and return if you switch back to ${from.code}.',
          }}',
          style: body,
        ),
      ],
      if (rounded.isNotEmpty) ...[
        gap(),
        Text(
          rounded.length == 1
              ? '1 amount will be rounded'
              : '${rounded.length} amounts will be rounded',
          style: AppTextStyles.h3.copyWith(color: c.textPrimary),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${to.code} has ${to.digits == 0 ? 'no' : 'only ${to.digits}'} '
          'decimal places. Halves round up, and the parts of a split still add '
          'up to its total. Rounding cannot be undone by switching back, so '
          'make a backup first if you need the exact amounts.',
          style: body,
        ),
        if (before.accounts.isNotEmpty) ...[
          gap(),
          Text('Account balances', style: AppTextStyles.labelStrong),
          for (final a in before.accounts)
            Text(
              '${a.name}: '
              '${move(Balances.accountBalanceMinor(before, a.id), Balances.accountBalanceMinor(after, a.id))}',
              style: quiet,
            ),
        ],
        gap(),
        Text('Each rounded amount', style: AppTextStyles.labelStrong),
      ],
    ];

    return Scaffold(
      appBar: AppBar(title: Text('Switch to ${to.code}?')),
      body: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.gutter),
        itemCount: intro.length + rounded.length,
        itemBuilder: (context, i) {
          if (i < intro.length) return intro[i];
          final r = rounded[i - intro.length];
          return Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text('${r.what}: ${move(r.before, r.after)}', style: quiet),
          );
        },
      ),
      // The app bar's back button is the way out without agreeing.
      bottomNavigationBar: BottomActionBar(
        primary: VaultButton(
          label: rounded.isEmpty ? 'Switch' : 'Round and switch',
          onPressed: () => Navigator.pop(context, true),
        ),
      ),
    );
  }
}
