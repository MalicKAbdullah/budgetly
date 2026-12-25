import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/widgets/money_text.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:intl/number_symbols_data.dart';

/// The formatter the published app uses for rupees, on every phone.
String published(int minor) => NumberFormat.currency(
  locale: 'en_US',
  symbol: 'Rs ',
  decimalDigits: minor % 100 != 0 ? 2 : 0,
).format(minor / 100.0);

/// What the field takes: the digits and marks shown, without the symbol.
String typedBack(NumberStyle style, int minor, Currency currency) => style
    .segments(minor, currency)
    .where((s) => s.part == MoneyPart.whole || s.part == MoneyPart.fraction)
    .map((s) => s.text)
    .join();

void main() {
  final jpy = Currencies.byCode('JPY');
  final usd = Currencies.byCode('USD');
  final kwd = Currencies.byCode('KWD');
  const pkr = Currencies.pkr;
  final kd = '\u2068${kwd.symbol}\u2069';
  const values = [0, 5, 50, 99999, 100000, 125000, 125050, 12345678, 987654321];

  tearDown(() => Money.useLocale('en_US'));

  group('rupees on an English phone are what the published app shows', () {
    for (final locale in ['en_US', 'en_GB', 'en_IN', 'en_ZA', 'en_PK']) {
      test(locale, () {
        Money.useLocale(locale);
        for (final v in [...values, -5, -125000, -12345678]) {
          expect(Money.format(v, pkr), published(v));
        }
        expect(Money.prefix(pkr), 'Rs ');
        expect(Money.suffix(pkr), isNull);
        expect(Money.toInput(125050, pkr), '1250.50');
        expect(Money.parse('1,250.50', pkr), 125050);
      });

      testWidgets('$locale amounts are set as before', (tester) async {
        Money.useLocale(locale);
        for (final (minor, showPlus) in [
          (125000, false),
          (-12345650, false),
          (500000, true),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.build(
                Brightness.light,
                accent: AppAccents.budgetly,
              ),
              home: Column(
                children: [
                  MoneyText(
                    minor / 100,
                    currency: 'Rs',
                    decimals: minor % 100 == 0 ? 0 : 2,
                    showPlus: showPlus,
                  ),
                  AmountText(minor, currency: pkr, showPlus: showPlus),
                ],
              ),
            ),
          );
          final texts = tester.widgetList<Text>(find.byType(Text)).toList();
          // Characters with the style each is painted in.
          List<(String, Color?, double?)> painted(Text text) {
            final out = <(String, Color?, double?)>[];
            void walk(InlineSpan span, TextStyle inherited) {
              final s = span as TextSpan;
              final style = inherited.merge(s.style);
              for (final ch in (s.text ?? '').split('')) {
                out.add((ch, style.color, style.fontSize));
              }
              for (final child in s.children ?? const <InlineSpan>[]) {
                walk(child, style);
              }
            }

            walk(text.textSpan!, const TextStyle());
            return out;
          }

          expect(painted(texts[1]), painted(texts[0]));
          expect(texts[1].semanticsLabel, texts[0].semanticsLabel);
        }
      });
    }
  });

  group('each locale writes 0, 2 and 3 decimal currencies its own way', () {
    // 1234567.5 (no half for yen) and, last, -1250 dollars.
    final expected = {
      'en_US': [
        '¥1,234,567',
        r'$1,234,567.50',
        '$kd 1,234,567.500',
        r'-$1,250',
      ],
      'de_DE': [
        '1.234.567\u00A0¥',
        '1.234.567,50\u00A0\$',
        '1.234.567,500\u00A0$kd',
        '-1.250\u00A0\$',
      ],
      'fr_FR': [
        '1\u202F234\u202F567\u00A0¥',
        '1\u202F234\u202F567,50\u00A0\$',
        '1\u202F234\u202F567,500\u00A0$kd',
        '-1\u202F250\u00A0\$',
      ],
      'hi_IN': [
        '¥12,34,567',
        r'$12,34,567.50',
        '$kd 12,34,567.500',
        r'-$1,250',
      ],
      'ar': [
        '\u200F1,234,567\u00A0¥',
        '\u200F1,234,567.50\u00A0\$',
        '\u200F1,234,567.500\u00A0$kd',
        '\u200F\u200E-1,250\u00A0\$',
      ],
      'ar_EG': [
        '\u200F١٬٢٣٤٬٥٦٧\u00A0¥',
        '\u200F١٬٢٣٤٬٥٦٧٫٥٠\u00A0\$',
        '\u200F١٬٢٣٤٬٥٦٧٫٥٠٠\u00A0$kd',
        '\u061C-\u200F١٬٢٥٠\u00A0\$',
      ],
      'sv_SE': [
        '1\u00A0234\u00A0567\u00A0¥',
        '1\u00A0234\u00A0567,50\u00A0\$',
        '1\u00A0234\u00A0567,500\u00A0$kd',
        '\u22121\u00A0250\u00A0\$',
      ],
    };
    expected.forEach((locale, shown) {
      test(locale, () {
        Money.useLocale(locale);
        expect([
          Money.format(1234567, jpy),
          Money.format(123456750, usd),
          Money.format(1234567500, kwd),
          Money.format(-125000, usd),
        ], shown);
      });
    });
  });

  test('every locale can type back every amount it shows', () {
    for (final locale in numberFormatSymbols.keys.cast<String>()) {
      final style = NumberStyle.of(locale);
      for (final currency in [jpy, usd, kwd]) {
        for (final v in values) {
          final why = '$locale ${currency.code} $v';
          expect(
            style.parse(typedBack(style, v, currency), currency.digits),
            v,
            reason: why,
          );
          expect(
            style.parse(style.toInput(v, currency.digits), currency.digits),
            v,
            reason: why,
          );
        }
      }
    }
  });

  test('no currency symbol holds the minus the patterns write', () {
    expect(Currencies.all.where((c) => c.symbol.contains('-')), isEmpty);
  });

  group('typed text is read one way only', () {
    int? read(String locale, String text, Currency currency) {
      Money.useLocale(locale);
      return Money.parse(text, currency);
    }

    test('German points group and commas divide', () {
      expect(read('de_DE', '1.250', usd), 125000);
      expect(read('de_DE', '1.250', jpy), 1250);
      expect(read('de_DE', '1.250', kwd), 1250000);
      expect(read('de_DE', '1,250', kwd), 1250);
      expect(read('de_DE', '12,50', usd), 1250);
      for (final text in ['12.50', '1.25', '1,250.00', '12.50,1']) {
        expect(read('de_DE', text, usd), isNull, reason: text);
        expect(
          Money.inputError(text, usd),
          'Not a number here. Write it like 1.234,50.',
        );
      }
      expect(Money.inputError('12,5', jpy), 'JPY has no decimal places.');
    });

    test('French and Swedish groups may be typed with a space', () {
      for (final locale in ['fr_FR', 'sv_SE']) {
        expect(read(locale, '1 250,5', usd), 125050);
        expect(read(locale, '1250,5', usd), 125050);
        expect(read(locale, '1.250', usd), isNull);
        expect(read(locale, '12 50', usd), isNull);
      }
    });

    test('Hindi groups in lakhs', () {
      expect(read('hi_IN', '12,34,567', usd), 123456700);
      expect(read('hi_IN', '1,000', jpy), 1000);
      expect(read('hi_IN', '1,234,567', usd), isNull);
      expect(read('hi_IN', '100,000', usd), isNull);
    });

    test('Arabic digits and keypad digits both read', () {
      expect(read('ar_EG', '١٢٫٥', usd), 1250);
      expect(read('ar_EG', '12٫5', usd), 1250);
      expect(read('ar_EG', '12.5', usd), isNull);
      expect(read('ar', '12.5', usd), 1250);
    });

    test('percentages follow the locale too', () {
      Money.useLocale('de_DE');
      expect(Money.parsePercent('33,33'), 3333);
      expect(Money.percentToInput(3333), '33,33');
      expect(Money.parsePercent('33.33'), isNull);
    });
  });

  test('an unknown locale is written as English', () {
    Money.useLocale('tlh');
    expect(Money.format(125050, usd), r'$1,250.50');
  });

  test('output in a font without the marks stays readable', () {
    bool latin1(int r) => r <= 0xFF;
    String print_(String locale) =>
        NumberStyle.of(locale).printable(latin1).format(-125050, usd);
    expect(print_('ar_EG'), '-1,250.50\u00A0\$');
    expect(print_('fr_FR'), '-1\u00A0250,50\u00A0\$');
    expect(print_('sv_SE'), '-1\u00A0250,50\u00A0\$');
    expect(print_('de_DE'), '-1.250,50\u00A0\$');
  });
}
