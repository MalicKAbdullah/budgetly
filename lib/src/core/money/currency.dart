import 'package:flutter/foundation.dart' show immutable;

part 'currency_table.dart';

/// One ISO 4217 currency.
@immutable
final class Currency {
  const Currency._(this.code, this.name, this.digits, this.symbol);

  final String code;
  final String name;

  /// Decimal places: a stored amount is an integer count of 10^-[digits]
  /// units.
  final int digits;
  final String symbol;

  /// How many minor units make one unit.
  int get minorPerUnit {
    var factor = 1;
    for (var i = 0; i < digits; i++) {
      factor *= 10;
    }
    return factor;
  }

  /// This currency written by its code, for output whose font cannot draw
  /// [symbol].
  Currency get byItsCode => Currency._(code, name, digits, code);

  @override
  bool operator ==(Object other) =>
      other is Currency && other.code == code && other.symbol == symbol;

  @override
  int get hashCode => Object.hash(code, symbol);

  @override
  String toString() => code;
}

abstract final class Currencies {
  /// The currency of data written without one, and the only currency bank
  /// alerts are read in.
  static const Currency pkr = Currency._('PKR', 'Pakistan Rupee', 2, 'Rs');

  /// Every currency, ordered by code.
  static final List<Currency> all = List.unmodifiable(_currencies.values);

  static Currency byCode(String code) =>
      _currencies[code] ??
      (throw FormatException('Unknown currency code "$code"'));

  /// The currency of an ISO 3166 region, or null when the region is unknown.
  static Currency? forRegion(String? region) {
    final code = _regionCurrency[region];
    return code == null ? null : byCode(code);
  }

  /// Currencies whose code, name or symbol contains [query].
  static List<Currency> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return [
      for (final c in all)
        if (c.code.toLowerCase().contains(q) ||
            c.name.toLowerCase().contains(q) ||
            c.symbol.toLowerCase().contains(q))
          c,
    ];
  }
}
