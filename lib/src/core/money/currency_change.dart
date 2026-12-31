import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/models/txn_split.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:intl/intl.dart';

/// A stored amount the new currency cannot hold exactly. [before] is in the old
/// currency's minor units, [after] in the new one's.
typedef RoundedAmount = ({String what, int before, int after});

/// Relabels a dataset to another currency. Nothing is converted: every amount
/// keeps the number it shows. Where the new currency has fewer decimal places
/// than an amount uses, it is rounded half away from zero and listed in
/// [rounded], so the owner can be told before agreeing.
final class CurrencyChange {
  CurrencyChange._(this.before, this.after, this.rounded);

  factory CurrencyChange(AppData data, Currency to) {
    final scale = _Scale(data.currency, to);
    String day(DateTime d) => DateFormat.yMMMd().format(d);
    String txnName(Txn t) {
      final label = t.note.isNotEmpty
          ? t.note
          : data.categoryById(t.categoryId)?.name ?? t.type.label;
      return '$label, ${day(t.date)}';
    }

    Txn txn(Txn t) {
      final name = txnName(t);
      final earmark = t.savingsEffectMinor;
      final total = scale.amount(t.splitTotalMinor, 'Split of $name');
      return t.copyWith(
        amountMinor: scale.amount(t.amountMinor, name),
        offsetMinor: scale.amount(t.offsetMinor, 'Offset in $name'),
        reimbursableMinor: t.reimbursableMinor > 0 ? total : 0,
        payableMinor: t.payableMinor == 0
            ? 0
            : t.reimbursableMinor > 0
            ? scale.amount(t.payableMinor, 'Owed on $name')
            : total,
        splits: scale.parts(t.splits, total, (s) {
          final person = data.personById(s.personId)?.name ?? 'Someone';
          return '$person\'s share of $name';
        }),
        savingsEffectMinor: earmark == null
            ? null
            : scale.amount(earmark, 'Savings set aside by $name'),
      );
    }

    final after = data.copyWith(
      currency: to,
      accounts: [
        for (final a in data.accounts)
          a.copyWith(
            openingBalanceMinor: scale.amount(
              a.openingBalanceMinor,
              'Opening balance of ${a.name}',
            ),
          ),
      ],
      categories: [
        for (final c in data.categories)
          c.copyWith(
            monthlyBudgetMinor: scale.amount(
              c.monthlyBudgetMinor,
              'Budget for ${c.name}',
            ),
          ),
      ],
      txns: [for (final t in data.txns) txn(t)],
      recurringTemplates: [
        for (final r in data.recurringTemplates)
          r.copyWith(
            amountMinor: scale.amount(
              r.amountMinor,
              'Repeating ${r.note.isNotEmpty ? r.note : r.type.label}',
            ),
            savingsEffectMinor: r.savingsEffectMinor == null
                ? null
                : scale.amount(
                    r.savingsEffectMinor!,
                    'Savings set aside by repeating '
                    '${r.note.isNotEmpty ? r.note : r.type.label}',
                  ),
          ),
      ],
      savingsTargetMinor: scale.amount(
        data.savingsTargetMinor,
        'Savings target',
      ),
    );
    return CurrencyChange._(data, after, scale.rounded);
  }

  final AppData before;
  final AppData after;
  final List<RoundedAmount> rounded;
}

/// Moves amounts between two numbers of decimal places.
final class _Scale {
  _Scale(Currency from, Currency to)
    : up = to.digits >= from.digits ? to.minorPerUnit ~/ from.minorPerUnit : 1,
      down = to.digits < from.digits ? from.minorPerUnit ~/ to.minorPerUnit : 1;

  final int up;
  final int down;
  final List<RoundedAmount> rounded = [];

  int amount(int minor, String what) {
    if (down == 1) return _multiply(minor);
    final magnitude = (minor.abs() + down ~/ 2) ~/ down;
    final result = minor < 0 ? -magnitude : magnitude;
    if (minor % down != 0) {
      rounded.add((what: what, before: minor, after: result));
    }
    return result;
  }

  /// The slices of a split, rounded together so they still add up to [total]:
  /// each is cut down, then the units left over go to the slices that lost the
  /// most.
  List<TxnSplit> parts(
    List<TxnSplit> splits,
    int total,
    String Function(TxnSplit) what,
  ) {
    if (splits.isEmpty) return splits;
    if (down == 1) {
      return [
        for (final s in splits)
          s.copyWith(amountMinor: _multiply(s.amountMinor)),
      ];
    }
    final result = [for (final s in splits) s.amountMinor ~/ down];
    final order = [for (var i = 0; i < splits.length; i++) i]
      ..sort((a, b) {
        final lost = (splits[b].amountMinor % down).compareTo(
          splits[a].amountMinor % down,
        );
        return lost != 0 ? lost : a.compareTo(b);
      });
    var left = total - result.fold<int>(0, (s, r) => s + r);
    for (final i in order.take(left)) {
      result[i]++;
      left--;
    }
    assert(left == 0, 'balanced slices are within one unit each of the total');
    return [
      for (var i = 0; i < splits.length; i++) ...[
        _record(splits[i], result[i], what),
      ],
    ];
  }

  TxnSplit _record(TxnSplit s, int result, String Function(TxnSplit) what) {
    if (s.amountMinor % down != 0) {
      rounded.add((what: what(s), before: s.amountMinor, after: result));
    }
    return s.copyWith(amountMinor: result);
  }

  int _multiply(int minor) {
    final result = minor * up;
    if (result ~/ up != minor) {
      throw StateError('An amount is too large for this currency.');
    }
    return result;
  }
}
