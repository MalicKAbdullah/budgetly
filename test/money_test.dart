import 'package:budgetly/src/core/logic/split_allocation.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final jpy = Currencies.byCode('JPY');
  final usd = Currencies.byCode('USD');
  final kwd = Currencies.byCode('KWD');
  final sar = Currencies.byCode('SAR');
  const pkr = Currencies.pkr;

  group('the currency table', () {
    test('carries each currency’s own decimal places', () {
      expect([jpy.digits, usd.digits, kwd.digits, pkr.digits], [0, 2, 3, 2]);
    });

    test('preselects by region, and nothing for an unknown one', () {
      expect(Currencies.forRegion('PK'), pkr);
      expect(Currencies.forRegion('US'), usd);
      expect(Currencies.forRegion('DE')!.code, 'EUR');
      expect(Currencies.forRegion(null), isNull);
      expect(Currencies.forRegion('ZZ'), isNull);
    });

    test('is searchable by code, name and symbol', () {
      expect(Currencies.search('kwd'), [kwd]);
      expect(Currencies.search('yen'), [jpy]);
      expect(Currencies.search(usd.symbol), contains(usd));
      expect(Currencies.search('zzzz'), isEmpty);
    });
  });

  group('format', () {
    test('keeps rupees as they have always read', () {
      expect(Money.format(125000, pkr), 'Rs 1,250');
      expect(Money.format(125050, pkr), 'Rs 1,250.50');
      expect(Money.format(-125000, pkr), '-Rs 1,250');
    });

    test('uses 0, 2 and 3 decimal places', () {
      expect(Money.format(1250, jpy), '¥1,250');
      expect(Money.format(125005, usd), r'$1,250.05');
      expect(Money.format(1250005, kwd), endsWith('1,250.005'));
      expect(Money.format(-5, kwd), endsWith('0.005'));
    });

    test('is exact beyond what a double holds', () {
      expect(Money.format(9007199254740993, usd), r'$90,071,992,547,409.93');
    });

    test('isolates a right-to-left symbol so digits stay in order', () {
      expect(sar.symbol, matches(RegExp(r'[\u0600-\u06FF]')));
      expect(Money.format(-1250000, sar), '-\u2068${sar.symbol}\u2069 12,500');
    });
  });

  group('parse', () {
    test('reads what people type, in the currency’s units', () {
      expect(Money.parse('1250', jpy), 1250);
      expect(Money.parse('1,250.00', jpy), 1250);
      expect(Money.parse('12.5', usd), 1250);
      expect(Money.parse('.5', usd), 50);
      expect(Money.parse('5.', usd), 500);
      expect(Money.parse(' 1,250.005 ', kwd), 1250005);
      expect(Money.parse('1,234,567', pkr), 123456700);
      expect(Money.parse('1.005', kwd), 1005);
    });

    test('refuses rather than rounds', () {
      expect(Money.parse('10.5', jpy), isNull);
      expect(Money.inputError('10.5', jpy), 'JPY has no decimal places.');
      expect(Money.parse('1.005', usd), isNull);
      expect(Money.inputError('1.005', usd), 'USD has only 2 decimal places.');
      expect(Money.inputError('1.0005', kwd), 'KWD has only 3 decimal places.');
    });

    test('never reads a decimal comma as thousands', () {
      expect(Money.parse('12,50', usd), isNull);
      expect(
        Money.inputError('12,50', usd),
        'Not a number here. Write it like 1,234.50.',
      );
    });

    test('rejects what is not an amount', () {
      for (final text in ['.', '-5', 'abc', '1e3', '1.2.3', '1 000']) {
        expect(Money.parse(text, usd), isNull, reason: text);
        expect(Money.inputError(text, usd), isNotNull, reason: text);
      }
      expect(Money.parse('', usd), isNull);
      expect(Money.inputError('', usd), isNull);
      expect(
        Money.inputError('99999999999999999999', usd),
        'That amount is too large.',
      );
    });

    test('is the inverse of toInput for every number of places', () {
      for (final currency in [jpy, usd, kwd]) {
        for (final minor in [0, 1, 999, 1000, 1250005]) {
          expect(Money.parse(Money.toInput(minor, currency), currency), minor);
        }
      }
    });
  });

  test('equal splits add up to the minor unit in every currency', () {
    for (final currency in [jpy, usd, kwd]) {
      final total = Money.parse('1000', currency)!;
      for (var parts = 1; parts <= 7; parts++) {
        final shares = SplitAllocation.equal(total, parts);
        expect(shares.fold<int>(0, (s, p) => s + p), total);
      }
    }
  });
}
