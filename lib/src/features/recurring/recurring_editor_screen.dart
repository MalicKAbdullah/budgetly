import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/category.dart';
import 'package:budgetly/src/core/models/recurring_template.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/widgets/txn_type_selector.dart';
import 'package:uuid/uuid.dart';

class RecurringEditorScreen extends ConsumerStatefulWidget {
  const RecurringEditorScreen({this.templateId, super.key});
  final String? templateId;

  @override
  ConsumerState<RecurringEditorScreen> createState() => _State();
}

class _State extends ConsumerState<RecurringEditorScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late TxnType _type;
  late RecurringInterval _interval;
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;
  late DateTime _start;
  late int _dayOfMonth;
  RecurringTemplate? _existing;
  String? _error;

  /// Fixed while the editor is open: the typed amount is read in it.
  late final Currency _currency;

  @override
  void initState() {
    super.initState();
    final data = ref.read(appDataProvider).requireValue;
    _currency = data.currency;
    final accounts = data.accounts;
    final e = widget.templateId == null
        ? null
        : data.recurringTemplates
              .where((t) => t.id == widget.templateId)
              .firstOrNull;
    _existing = e;
    if (e != null) {
      _type = e.type;
      _interval = e.interval;
      _amount.text = Money.toInput(e.amountMinor, _currency);
      _accountId = data.accountById(e.accountId)?.id;
      _toAccountId = data.accountById(e.toAccountId)?.id;
      _categoryId = data.categoryById(e.categoryId)?.id;
      _start = e.nextRunDate;
      // A weekly schedule has no day of the month of its own.
      _dayOfMonth = e.interval == RecurringInterval.weekly
          ? e.nextRunDate.day
          : e.dayOfMonth;
      _note.text = e.note;
    } else {
      _type = TxnType.expense;
      _interval = RecurringInterval.monthly;
      _start = DateTime.now();
      _dayOfMonth = _start.day;
      _accountId = accounts.isNotEmpty ? accounts.first.id : null;
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final minor = Money.parse(_amount.text, _currency);
    if (minor == null || minor <= 0) {
      setState(
        () => _error =
            Money.inputError(_amount.text, _currency) ??
            'Enter a valid amount.',
      );
      return;
    }
    if (_accountId == null) {
      setState(() => _error = 'Choose an account.');
      return;
    }
    if (_type == TxnType.transfer &&
        (_toAccountId == null || _toAccountId == _accountId)) {
      setState(() => _error = 'Choose a different destination account.');
      return;
    }
    final base =
        _existing ??
        RecurringTemplate(
          id: const Uuid().v4(),
          type: _type,
          amountMinor: minor,
          accountId: _accountId!,
          interval: _interval,
          nextRunDate: _start,
          createdAt: DateTime.now(),
        );
    final template = base.copyWith(
      type: _type,
      amountMinor: minor,
      accountId: _accountId,
      toAccountId: _type == TxnType.transfer ? _toAccountId : null,
      categoryId: _type == TxnType.expense ? _categoryId : null,
      note: _note.text.trim(),
      interval: _interval,
      nextRunDate: _start,
      dayOfMonth: _dayOfMonth,
    );
    await ref.read(appDataProvider.notifier).saveRecurring(template);
    if (mounted) context.pop();
  }

  Future<void> _delete() async {
    if (_existing == null) return;
    await ref.read(appDataProvider.notifier).deleteRecurring(_existing!.id);
    if (mounted) context.pop();
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    // Confirming the date already shown must not move a schedule set for the
    // 31st to the 28th just because February is showing it.
    if (picked == null || DateUtils.isSameDay(picked, _start)) return;
    setState(() {
      _start = picked;
      _dayOfMonth = picked.day;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appDataProvider).valueOrNull;
    final accounts = data?.accounts ?? const <Account>[];
    final categories = data?.categories ?? const <Category>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(_existing == null ? 'New recurring' : 'Edit recurring'),
        actions: [
          if (_existing != null)
            IconButton(
              onPressed: _delete,
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: accounts.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: AppEmptyState(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'No accounts yet',
                  message: 'Add an account first (Settings).',
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                AppSpacing.sm,
                AppSpacing.gutter,
                AppSpacing.xl,
              ),
              children: [
                TxnTypeSelector(
                  value: _type,
                  onChanged: (t) => setState(() => _type = t),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppTextField(
                  controller: _amount,
                  label: 'Amount',
                  prefixText: Money.prefix(_currency),
                  suffixText: Money.suffix(_currency),
                  errorText:
                      _error ?? Money.inputError(_amount.text, _currency),
                  textStyle: AppTextStyles.numberMedium,
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: _currency.digits > 0,
                  ),
                  onChanged: (_) => setState(() => _error = null),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _accountId,
                  decoration: InputDecoration(
                    labelText: _type == TxnType.transfer
                        ? 'From account'
                        : 'Account',
                  ),
                  items: [
                    for (final a in accounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => setState(() => _accountId = v),
                ),
                if (_type == TxnType.transfer) ...[
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _toAccountId,
                    decoration: const InputDecoration(labelText: 'To account'),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(value: a.id, child: Text(a.name)),
                    ],
                    onChanged: (v) => setState(() => _toAccountId = v),
                  ),
                ],
                if (_type == TxnType.expense) ...[
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _categoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Uncategorized'),
                      ),
                      for (final c in categories)
                        DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) => setState(() => _categoryId = v),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Repeats',
                  style: AppTextStyles.labelStrong.copyWith(
                    color: SuiteColors.of(context).textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppSegmentedControl<RecurringInterval>(
                  height: 48,
                  segments: [
                    for (final i in RecurringInterval.values)
                      AppSegment(value: i, label: i.label),
                  ],
                  selected: _interval,
                  onChanged: (v) => setState(() => _interval = v),
                ),
                const SizedBox(height: AppSpacing.md),
                RowGroup(
                  children: [
                    AppListRow(
                      leading: const IconBadge(icon: Icons.event_outlined),
                      title: 'Starts / next run',
                      trailing: Text(
                        DateFormat.yMMMd().format(_start),
                        style: AppTextStyles.labelStrong.copyWith(
                          color: SuiteColors.of(context).accent,
                        ),
                      ),
                      onTap: _pickStart,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(controller: _note, label: 'Note (optional)'),
                const SizedBox(height: AppSpacing.xl),
                VaultButton(label: 'Save', onPressed: _save),
              ],
            ),
    );
  }
}
