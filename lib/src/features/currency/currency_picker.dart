import 'package:budgetly/src/core/money/money.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';

/// A searchable list of every currency, scrolling as one with [header] so
/// large text never squeezes the list out of view.
class CurrencyPicker extends StatefulWidget {
  const CurrencyPicker({
    required this.selected,
    required this.onSelected,
    this.header,
    super.key,
  });

  final Currency? selected;
  final ValueChanged<Currency> onSelected;
  final Widget? header;

  @override
  State<CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<CurrencyPicker> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final found = Currencies.search(_query.text);
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.sm,
            AppSpacing.gutter,
            AppSpacing.smd,
          ),
          sliver: SliverList.list(
            children: [
              ?widget.header,
              AppTextField(
                controller: _query,
                label: 'Search currencies',
                prefixIcon: Icons.search_rounded,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        if (found.isEmpty)
          const SliverToBoxAdapter(
            child: AppEmptyState(
              compact: true,
              icon: Icons.search_off_rounded,
              title: 'No currency matches',
              message: 'Try a code like USD, a name or a symbol.',
            ),
          )
        else
          SliverList.separated(
            itemCount: found.length,
            separatorBuilder: (_, _) => Divider(height: 1, color: c.hairline),
            itemBuilder: (context, i) {
              final currency = found[i];
              final selected = currency == widget.selected;
              return Semantics(
                button: true,
                selected: selected,
                child: AppListRow(
                  title: currency.symbol == currency.code
                      ? currency.code
                      : '${currency.code} (${Money.symbol(currency)})',
                  subtitle: currency.name,
                  subtitleMaxLines: 4,
                  trailing: selected
                      ? Icon(Icons.check_rounded, color: c.accent)
                      : null,
                  onTap: () => widget.onSelected(currency),
                ),
              );
            },
          ),
      ],
    );
  }
}
