import 'package:budgetly/src/core/money/currency.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:intl/intl.dart';
import 'package:intl/number_symbols.dart';
import 'package:intl/number_symbols_data.dart';

/// What a piece of a formatted amount is, so it can be set differently.
enum MoneyPart { sign, symbol, whole, fraction }

typedef MoneySegment = ({String text, MoneyPart part});

/// The text around the digits: a CLDR subpattern split at its number.
typedef _Affixes = ({String prefix, String suffix});

/// How one locale writes numbers and money, from intl's CLDR data. Formatting
/// and parsing both live here, so whatever is shown can be typed back.
@immutable
final class NumberStyle {
  /// The style of [localeTag] (`de-DE`, `hi_IN`). A locale CLDR has no number
  /// data for is written as `en`.
  factory NumberStyle.of(String localeTag) {
    final name = Intl.verifiedLocale(
      localeTag,
      NumberFormat.localeExists,
      onFailure: (_) => 'en',
    )!;
    final symbols = numberFormatSymbols[name] as NumberSymbols;
    final patterns = symbols.CURRENCY_PATTERN.split(';');
    final positive = _affixes(patterns.first);
    return NumberStyle._(
      language: name.split('_').first,
      decimal: symbols.DECIMAL_SEP,
      group: symbols.GROUP_SEP,
      minus: symbols.MINUS_SIGN,
      zero: symbols.ZERO_DIGIT.runes.single,
      lakh: symbols.DECIMAL_PATTERN.startsWith('#,##,'),
      positive: positive,
      negative: patterns.length > 1
          ? _affixes(patterns[1])
          : (prefix: '-${positive.prefix}', suffix: positive.suffix),
    );
  }

  const NumberStyle._({
    required this.language,
    required this.decimal,
    required this.group,
    required this.minus,
    required int zero,
    required bool lakh,
    required _Affixes positive,
    required _Affixes negative,
  }) : _zero = zero,
       _lakh = lakh,
       _positive = positive,
       _negative = negative;

  final String language;
  final String decimal;
  final String group;
  final String minus;
  final int _zero;

  /// Groups of two above the first three: 12,34,567.
  final bool _lakh;
  final _Affixes _positive;
  final _Affixes _negative;

  static final RegExp _number = RegExp(r'#[#,]*0(?:\.0+)?');
  static final RegExp _bidiMarks = RegExp(r'[\u061C\u200E\u200F\u2066-\u2069]');
  static final RegExp _rightToLeft = RegExp(
    r'[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]',
  );
  static final RegExp _endsInLetter = RegExp(r'[\p{L}.]$', unicode: true);
  static final RegExp _startsWithLetter = RegExp(r'^[\p{L}.]', unicode: true);
  static final BigInt _largest = BigInt.from(0x7FFFFFFFFFFFFFFF);

  static _Affixes _affixes(String pattern) {
    final number = _number.firstMatch(pattern)!;
    return (
      prefix: pattern.substring(0, number.start),
      suffix: pattern.substring(number.end),
    );
  }

  /// The currency's symbol, isolated when it reads right to left so it cannot
  /// reorder the sign and digits around it.
  static String symbol(Currency currency) =>
      _rightToLeft.hasMatch(currency.symbol)
      ? '\u2068${currency.symbol}\u2069'
      : currency.symbol;

  /// A letter symbol the pattern sets against the digits is spaced off them.
  String _prefixText(String affix, Currency currency) {
    final spaced =
        affix.endsWith('¤') && _endsInLetter.hasMatch(currency.symbol);
    return '${affix.replaceAll('¤', symbol(currency))}${spaced ? ' ' : ''}';
  }

  String _suffixText(String affix, Currency currency) {
    final spaced =
        affix.startsWith('¤') && _startsWithLetter.hasMatch(currency.symbol);
    return '${spaced ? '\u00A0' : ''}'
        '${affix.replaceAll('¤', symbol(currency))}';
  }

  /// What an amount field shows before the digits; null when the symbol
  /// follows them.
  String? fieldPrefix(Currency currency) => _positive.prefix.contains('¤')
      ? _prefixText(_positive.prefix, currency)
      : null;

  String? fieldSuffix(Currency currency) => _positive.suffix.contains('¤')
      ? _suffixText(_positive.suffix, currency)
      : null;

  /// [minor] as its parts in reading order. A whole amount shows no decimal
  /// places; any other shows all of the currency's.
  List<MoneySegment> segments(int minor, Currency currency) {
    final affixes = minor < 0 ? _negative : _positive;
    final (whole, fraction) = _digitsOf(minor, currency.digits);
    return [
      ..._affixSegments(_prefixText(affixes.prefix, currency)),
      (text: _native(_grouped(whole)), part: MoneyPart.whole),
      if (fraction != null)
        (text: '$decimal${_native(fraction)}', part: MoneyPart.fraction),
      ..._affixSegments(_suffixText(affixes.suffix, currency)),
    ];
  }

  Iterable<MoneySegment> _affixSegments(String text) sync* {
    // The pattern writes the minus as '-'; a currency symbol never holds one.
    final pieces = text.split('-');
    for (var i = 0; i < pieces.length; i++) {
      if (i > 0) yield (text: minus, part: MoneyPart.sign);
      if (pieces[i].isNotEmpty) {
        yield (text: pieces[i], part: MoneyPart.symbol);
      }
    }
  }

  /// e.g. `$1,250.50`, `1.250,50 €`, `Rs 12,34,567`.
  String format(int minor, Currency currency) =>
      segments(minor, currency).map((s) => s.text).join();

  /// Text for an editable field: the inverse of [parse], with no grouping or
  /// symbol. [digits] is the number of decimal places of [scaled].
  String toInput(int scaled, int digits) {
    final (whole, fraction) = _digitsOf(scaled, digits);
    return '${scaled < 0 ? minus : ''}${_native(whole)}'
        '${fraction == null ? '' : '$decimal${_native(fraction)}'}';
  }

  /// Typed text as an integer with [digits] decimal places, or null when it
  /// is empty or [error] explains what is wrong with it.
  int? parse(String text, int digits) => _read(text, digits).value;

  /// Why [text] is not a number written this way with at most [digits]
  /// decimal places; null when it is one, or empty. [unit] names what is
  /// being typed.
  String? error(String text, int digits, {required String unit}) =>
      _read(text, digits).problem?.call(unit);

  ({int? value, String Function(String unit)? problem}) _read(
    String text,
    int digits,
  ) {
    final typed = _normalised(text);
    if (typed.isEmpty) return (value: null, problem: null);

    // Grouping is optional, but where present it must be exactly this
    // locale's: a misplaced separator is never read as something else.
    final g = RegExp.escape(_typable(group));
    final grouped = _lakh
        ? '\\d{1,2}(?:$g\\d{2})*$g\\d{3}'
        : '\\d{1,3}(?:$g\\d{3})+';
    final match = RegExp(
      '^($grouped|\\d*)(?:${RegExp.escape(decimal)}(\\d*))?\$',
    ).firstMatch(typed);
    final whole = match?.group(1)?.replaceAll(_typable(group), '') ?? '';
    final typedFraction = match?.group(2) ?? '';
    if (match == null || (whole.isEmpty && typedFraction.isEmpty)) {
      // 1234, with every decimal place the field takes, shows both marks.
      var scale = 1;
      for (var i = 0; i < digits; i++) {
        scale *= 10;
      }
      final (w, f) = _digitsOf(1234 * scale + scale ~/ 2, digits);
      final example =
          '${_native(_grouped(w))}'
          '${f == null ? '' : '$decimal${_native(f)}'}';
      return (
        value: null,
        problem: (_) => 'Not a number here. Write it like $example.',
      );
    }
    final fraction = typedFraction.replaceFirst(RegExp(r'0+$'), '');
    if (fraction.length > digits) {
      return (
        value: null,
        problem: (unit) => digits == 0
            ? '$unit has no decimal places.'
            : '$unit has only $digits decimal places.',
      );
    }
    final scaled = BigInt.parse('0$whole${fraction.padRight(digits, '0')}');
    if (scaled > _largest) {
      return (value: null, problem: (_) => 'That amount is too large.');
    }
    return (value: scaled.toInt(), problem: null);
  }

  /// Separators no keyboard offers, as the key that stands for them: any
  /// space for a space, an apostrophe for a typographic one.
  static String _typable(String separator) => switch (separator) {
    '\u00A0' || '\u202F' => ' ',
    '\u2019' => "'",
    _ => separator,
  };

  /// [text] with this locale's digits as ASCII (keypads type either) and the
  /// separators as [_typable] writes them.
  String _normalised(String text) {
    final ascii = String.fromCharCodes([
      for (final r in text.replaceAll(_bidiMarks, '').runes)
        r >= _zero && r < _zero + 10 ? 0x30 + r - _zero : r,
    ]);
    final separated = switch (_typable(group)) {
      ' ' => ascii.replaceAll(RegExp(r'[\u00A0\u202F]'), ' '),
      "'" => ascii.replaceAll('\u2019', "'"),
      _ => ascii,
    };
    return separated.trim();
  }

  /// The whole digits and, unless it is zero, the decimal digits of [scaled],
  /// both in ASCII and without sign.
  static (String, String?) _digitsOf(int scaled, int digits) {
    final text = scaled.abs().toString().padLeft(digits + 1, '0');
    final cut = text.length - digits;
    final fraction = text.substring(cut);
    return (
      text.substring(0, cut),
      fraction.replaceAll('0', '').isEmpty ? null : fraction,
    );
  }

  String _grouped(String whole) {
    var head = whole;
    final groups = <String>[];
    var size = 3;
    while (head.length > size) {
      groups.insert(0, head.substring(head.length - size));
      head = head.substring(0, head.length - size);
      if (_lakh) size = 2;
    }
    return [head, ...groups].join(group);
  }

  String _native(String ascii) => _zero == 0x30
      ? ascii
      : String.fromCharCodes([
          for (final u in ascii.codeUnits)
            u >= 0x30 && u <= 0x39 ? _zero + u - 0x30 : u,
        ]);

  /// This style for output set in a font that [canDraw] only some
  /// characters. Direction marks are dropped, and digits or separators the
  /// font lacks are written as `en` writes them.
  NumberStyle printable(bool Function(int rune) canDraw) {
    bool drawable(String s) => s.runes.every(canDraw);
    String plain(String s) {
      final bare = s.replaceAll(_bidiMarks, '');
      return drawable(bare) ? bare : bare.replaceAll('\u202F', '\u00A0');
    }

    final numbers =
        drawable(plain(decimal)) &&
        drawable(plain(group)) &&
        drawable(String.fromCharCode(_zero));
    final sign = plain(minus);
    return NumberStyle._(
      language: language,
      decimal: numbers ? plain(decimal) : '.',
      group: numbers ? plain(group) : ',',
      minus: drawable(sign) ? sign : '-',
      zero: numbers ? _zero : 0x30,
      lakh: _lakh,
      positive: (
        prefix: plain(_positive.prefix),
        suffix: plain(_positive.suffix),
      ),
      negative: (
        prefix: plain(_negative.prefix),
        suffix: plain(_negative.suffix),
      ),
    );
  }
}
