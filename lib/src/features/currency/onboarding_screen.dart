import 'package:budgetly/src/core/money/currency.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/features/currency/currency_picker.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The first screen of a new install: choosing the currency creates the vault.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  /// Preselected from the device region; nothing when it has none.
  late Currency? _selected = Currencies.forRegion(
    View.of(context).platformDispatcher.locale.countryCode,
  );
  bool _saving = false;

  Future<void> _continue() async {
    setState(() => _saving = true);
    await ref.read(appDataProvider.notifier).start(_selected!);
    if (mounted) context.go('/dashboard');
  }

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final selected = _selected;
    return Scaffold(
      body: SafeArea(
        child: CurrencyPicker(
          selected: selected,
          onSelected: (currency) => setState(() => _selected = currency),
          header: Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.lg,
              bottom: AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Choose your currency',
                    style: AppTextStyles.h1.copyWith(color: c.textPrimary),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Every amount in Budgetly is in this one currency. You can '
                  'change it later in Settings.',
                  style: AppTextStyles.body.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: BottomActionBar(
        primary: VaultButton(
          label: selected == null
              ? 'Choose a currency'
              : 'Use ${selected.code}',
          onPressed: selected == null || _saving ? null : _continue,
        ),
      ),
    );
  }
}
