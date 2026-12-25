import 'package:budgetly/src/core/money/currency.dart';
import 'package:budgetly/src/core/money/number_style.dart';

export 'package:budgetly/src/core/money/currency.dart';
export 'package:budgetly/src/core/money/number_style.dart';

/// Money is stored everywhere as an integer number of **minor units** of the
/// vault's currency ([Currency.digits] decimal places). Formatting and parsing
/// stay in integers, so no amount is ever rounded on the way in or out.
///
/// Amounts are written and read the way the phone's locale does it.
abstract final class Money {
  /// The phone's [NumberStyle], set by [useLocale] before anything is shown.
  static late NumberStyle _device;

  static final NumberStyle _english = NumberStyle.of('en');

  static void useLocale(String localeTag) =>
      _device = NumberStyle.of(localeTag);

  /// The style amounts in [currency] use. Rupee amounts on an English-language
  /// phone are written `Rs 1,234,567` in every region, including those whose
  /// English groups in lakhs.
  static NumberStyle styleFor(Currency currency) =>
      currency.code == Currencies.pkr.code && _device.language == 'en'
      ? _english
      : _device;

  static String format(int minor, Currency currency) =>
      styleFor(currency).format(minor, currency);

  static String symbol(Currency currency) => NumberStyle.symbol(currency);

  static String? prefix(Currency currency) =>
      styleFor(currency).fieldPrefix(currency);

  static String? suffix(Currency currency) =>
      styleFor(currency).fieldSuffix(currency);

  static String toInput(int minor, Currency currency) =>
      styleFor(currency).toInput(minor, currency.digits);

  static int? parse(String text, Currency currency) =>
      styleFor(currency).parse(text, currency.digits);

  static String? inputError(String text, Currency currency) =>
      styleFor(currency).error(text, currency.digits, unit: currency.code);

  /// Percentages of a payment are typed with up to two decimal places.
  static const int percentDigits = 2;

  static String percentToInput(int basisPoints) =>
      _device.toInput(basisPoints, percentDigits);

  static int? parsePercent(String text) => _device.parse(text, percentDigits);

  static String? percentError(String text) =>
      _device.error(text, percentDigits, unit: 'A percentage');
}
