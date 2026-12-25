import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:budgetly/src/core/money/money.dart';

/// An amount shown at the end of a row.
///
/// A bare `Text` in `ListTile.trailing` takes whatever width its digits need
/// and steals it from the title, so a long balance quietly truncates the
/// category name beside it. Capping the width and letting the figure shrink
/// inside that cap keeps both readable: the row's shape stops depending on how
/// much money the transaction happened to involve.
final class MoneyTrailing extends StatelessWidget {
  const MoneyTrailing({
    required this.amount,
    this.secondary,
    this.color,
    this.maxWidth = 132,
    super.key,
  });

  final String amount;

  /// A quieter second line, e.g. the full bill behind the owner's share.
  final String? secondary;
  final Color? color;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final subtle = Theme.of(context).colorScheme.onSurfaceVariant;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ValueText(
            amount,
            style: AppTextStyles.number,
            color: color,
            alignment: AlignmentDirectional.centerEnd,
          ),
          if (secondary != null) ...[
            const SizedBox(height: 2),
            ValueText(
              secondary!,
              style: AppTextStyles.caption,
              color: subtle,
              alignment: AlignmentDirectional.centerEnd,
            ),
          ],
        ],
      ),
    );
  }
}

/// An amount on the right-hand side of a `Row`, sharing the width with a label
/// on the left. [flex] is the share this figure gets; the label takes the rest.
final class MoneyCell extends StatelessWidget {
  const MoneyCell({
    required this.amount,
    this.color,
    this.style,
    this.flex = 3,
    super.key,
  });

  final String amount;
  final Color? color;
  final TextStyle? style;
  final int flex;

  @override
  Widget build(BuildContext context) => Expanded(
    flex: flex,
    child: ValueText(
      amount,
      style: style ?? AppTextStyles.numberSmall,
      color: color,
      alignment: AlignmentDirectional.centerEnd,
    ),
  );
}

/// A stored amount in minor units, set as the suite's `MoneyText` sets money
/// (tabular figures, a true minus, the symbol and decimals smaller than the
/// whole) but in the order, grouping and marks of the phone's locale.
///
/// Shrinks to fit a bounded width: a truncated balance is a different number.
final class AmountText extends StatelessWidget {
  const AmountText(
    this.minor, {
    required this.currency,
    this.style,
    this.tone = MoneyTone.neutral,
    this.showPlus = false,
    this.color,
    this.alignment = AlignmentDirectional.centerStart,
    super.key,
  });

  final int minor;
  final Currency currency;
  final TextStyle? style;
  final MoneyTone tone;
  final bool showPlus;
  final Color? color;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    final base = (style ?? AppTextStyles.number).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final ink =
        color ??
        switch (tone) {
          MoneyTone.neutral => base.color ?? c.textPrimary,
          MoneyTone.positive => c.positive,
          MoneyTone.negative => c.negative,
          MoneyTone.signed =>
            minor < 0
                ? c.negative
                : minor > 0
                ? c.positive
                : (base.color ?? c.textPrimary),
        };
    final size = base.fontSize ?? 17;
    final scale = size >= 30 ? 0.6 : 0.8;
    final small = base.copyWith(
      color: tone == MoneyTone.neutral && color == null ? c.textSecondary : ink,
      fontSize: size * scale,
      letterSpacing: (base.letterSpacing ?? 0) * scale,
    );
    final segments = [
      if (showPlus && minor > 0) (text: '+', part: MoneyPart.sign),
      for (final s in Money.styleFor(currency).segments(minor, currency))
        switch (s.part) {
          MoneyPart.sign => (
            text: s.text.replaceAll('-', '\u2212'),
            part: s.part,
          ),
          // As `MoneyText` does, a thin space sets the symbol off.
          MoneyPart.symbol => (
            text: s.text.replaceAll(' ', '\u2009'),
            part: s.part,
          ),
          MoneyPart.whole || MoneyPart.fraction => s,
        },
    ];

    final text = Text.rich(
      TextSpan(
        style: base.copyWith(color: ink),
        children: [
          for (final s in segments)
            TextSpan(
              text: s.text,
              style: s.part == MoneyPart.symbol || s.part == MoneyPart.fraction
                  ? small
                  : null,
            ),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      semanticsLabel: segments.map((s) => s.text).join(),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) return text;
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: text,
        );
      },
    );
  }
}
