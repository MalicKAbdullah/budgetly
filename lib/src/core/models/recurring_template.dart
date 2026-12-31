import 'package:flutter/foundation.dart' show immutable;
import 'package:budgetly/src/core/models/txn.dart';

enum RecurringInterval {
  weekly('Weekly'),
  monthly('Monthly'),
  yearly('Yearly');

  const RecurringInterval(this.label);
  final String label;

  static RecurringInterval parse(String? raw) =>
      RecurringInterval.values.firstWhere(
        (i) => i.name == raw,
        orElse: () => RecurringInterval.monthly,
      );
}

/// A repeating transaction (salary, rent, a subscription). On each app open,
/// due occurrences are materialized into real transactions.
///
/// [savingsEffectMinor] rides onto every generated transaction as that
/// transaction's own earmark, so a salary can reserve a set amount even though
/// salary is not in a savings category.
@immutable
final class RecurringTemplate {
  RecurringTemplate({
    required this.id,
    required this.type,
    required this.amountMinor,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    this.note = '',
    required this.interval,
    required this.nextRunDate,
    this.active = true,
    this.savingsEffectMinor,
    int? dayOfMonth,
    required this.createdAt,
  }) : dayOfMonth = dayOfMonth ?? nextRunDate.day;

  factory RecurringTemplate.fromJson(Map<String, dynamic> json) =>
      RecurringTemplate(
        id: json['id'] as String,
        type: TxnType.parse(json['type'] as String?),
        amountMinor: (json['amountMinor'] as num).toInt(),
        accountId: json['accountId'] as String,
        toAccountId: json['toAccountId'] as String?,
        categoryId: json['categoryId'] as String?,
        note: json['note'] as String? ?? '',
        interval: RecurringInterval.parse(json['interval'] as String?),
        nextRunDate: DateTime.parse(json['nextRunDate'] as String),
        active: json['active'] as bool? ?? true,
        savingsEffectMinor: (json['savingsEffectMinor'] as num?)?.toInt(),
        dayOfMonth: (json['dayOfMonth'] as num?)?.toInt(),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  final String id;
  final TxnType type;
  final int amountMinor;
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final String note;
  final RecurringInterval interval;
  final DateTime nextRunDate;
  final bool active;

  /// Earmarked on each generated transaction. `null` lets each generated
  /// transaction inherit its category's rule.
  final int? savingsEffectMinor;

  /// The day of the month a monthly or yearly schedule falls on. Kept apart
  /// from [nextRunDate], which is earlier than this in a month too short for
  /// it. A vault that does not record it has only [nextRunDate] to go by.
  final int dayOfMonth;

  final DateTime createdAt;

  RecurringTemplate copyWith({
    TxnType? type,
    int? amountMinor,
    String? accountId,
    Object? toAccountId = _keep,
    Object? categoryId = _keep,
    String? note,
    RecurringInterval? interval,
    DateTime? nextRunDate,
    bool? active,
    Object? savingsEffectMinor = _keep,
    int? dayOfMonth,
  }) => RecurringTemplate(
    id: id,
    type: type ?? this.type,
    amountMinor: amountMinor ?? this.amountMinor,
    accountId: accountId ?? this.accountId,
    toAccountId: toAccountId == _keep
        ? this.toAccountId
        : toAccountId as String?,
    categoryId: categoryId == _keep ? this.categoryId : categoryId as String?,
    note: note ?? this.note,
    interval: interval ?? this.interval,
    nextRunDate: nextRunDate ?? this.nextRunDate,
    active: active ?? this.active,
    savingsEffectMinor: savingsEffectMinor == _keep
        ? this.savingsEffectMinor
        : savingsEffectMinor as int?,
    dayOfMonth: dayOfMonth ?? this.dayOfMonth,
    createdAt: createdAt,
  );

  /// Sentinel separating "leave this field alone" from "clear it".
  static const Object _keep = Object();

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'amountMinor': amountMinor,
    'accountId': accountId,
    if (toAccountId != null) 'toAccountId': toAccountId,
    if (categoryId != null) 'categoryId': categoryId,
    'note': note,
    'interval': interval.name,
    'nextRunDate': nextRunDate.toIso8601String(),
    'active': active,
    if (savingsEffectMinor != null) 'savingsEffectMinor': savingsEffectMinor,
    'dayOfMonth': dayOfMonth,
    'createdAt': createdAt.toIso8601String(),
  };
}
