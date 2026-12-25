import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/logic/people.dart';
import 'package:budgetly/src/core/logic/settle_match.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/captured_notice.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/features/capture/review_fields.dart';
import 'package:budgetly/src/features/capture/sms_parser.dart';
import 'package:budgetly/src/features/capture/split_draft.dart';
import 'package:budgetly/src/features/capture/split_section.dart';
import 'package:budgetly/src/features/capture/transfer_hint.dart';
import 'package:budgetly/src/features/people/person_picker.dart';
import 'package:budgetly/src/features/people/settle_suggestions.dart';
import 'package:uuid/uuid.dart';

/// Opens the review sheet for one captured notification. A modal sheet, never
/// an inline form — the whole point is that the confirm step is unmissable.
Future<void> showCaptureReviewSheet(
  BuildContext context,
  CapturedNotice notice,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _ReviewSheet(notice: notice),
);

class _ReviewSheet extends ConsumerStatefulWidget {
  const _ReviewSheet({required this.notice});
  final CapturedNotice notice;

  @override
  ConsumerState<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends ConsumerState<_ReviewSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  TxnCandidate? _candidate;
  late CaptureMode _mode;
  late bool _transferSuggested;
  late DateTime _date;
  String? _accountId;
  String? _toAccountId;
  String? _categoryId;

  /// The person this money squares up with, chosen from the suggestions.
  SettleSuggestion? _settle;

  /// Dividing the payment among people and categories. Never combined with
  /// [_settle]: a settlement is money in transit that costs the owner nothing,
  /// while a split is spending with receivables — the ledger keeps the two on
  /// different transactions ([Txn.personId] vs [Txn.splits]).
  late final CaptureSplitDraft _split;

  /// Fixed while the sheet is open: the typed amounts are read in it.
  late final Currency _currency;
  bool _isSplit = false;

  @override
  void initState() {
    super.initState();
    _currency = ref.read(appDataProvider).requireValue.currency;
    _split = CaptureSplitDraft(_currency);
    final parsed = SmsParser.parse(
      sender: 'notification',
      body: widget.notice.rawText,
    );
    _candidate = parsed;
    _mode = CaptureModeHint.suggest(
      rawText: widget.notice.rawText,
      parsed: parsed,
    );
    _transferSuggested = _mode == CaptureMode.transfer;
    _date = parsed?.when ?? widget.notice.capturedAt;
    // Unparseable messages open with a blank amount for manual entry, so there
    // is always a path to add rather than a dead end.
    if (parsed != null) {
      _amount.text = Money.toInput(parsed.amountMinor, _currency);
    }
    if (parsed?.merchant != null) _note.text = parsed!.merchant!;
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _split.dispose();
    super.dispose();
  }

  int get _totalMinor => Money.parse(_amount.text, _currency) ?? 0;

  /// Splitting only divides spending, and never alongside a settlement.
  bool get _splitOn =>
      _isSplit && _mode == CaptureMode.expense && _settle == null;

  Future<void> _addPerson() async {
    final person = await showPersonPicker(context, exclude: _split.personIds);
    if (person == null) return;
    setState(() => _split.addPerson(person.id));
  }

  bool get _isTransfer => _mode == CaptureMode.transfer;

  List<SettleSuggestion> _suggestions(AppData data) => SettleMatch.suggest(
    positions: PeopleLedger.openPositions(data),
    type: _mode.txnType,
    amountMinor: Money.parse(_amount.text, _currency),
    text: widget.notice.rawText,
  );

  /// True when the chosen settlement leaves nothing over — a category would
  /// then describe spending that is not there.
  bool get _settlesWhole {
    final s = _settle;
    final minor = Money.parse(_amount.text, _currency);
    return s != null && minor != null && minor <= s.openMinor;
  }

  /// Picks the accounts the two ends of a withdrawal usually mean: money out
  /// of the bank/card the alert came from, into wherever cash is kept.
  void _fillDefaults(List<Account> accounts) {
    if (accounts.isEmpty) return;
    _accountId ??= accounts
        .firstWhere(
          (a) => a.type == AccountType.bank || a.type == AccountType.card,
          orElse: () => accounts.first,
        )
        .id;
    if (!_isTransfer || _toAccountId != null) return;
    final cash = accounts
        .where((a) => a.id != _accountId && a.type == AccountType.cash)
        .firstOrNull;
    _toAccountId =
        (cash ?? accounts.where((a) => a.id != _accountId).firstOrNull)?.id;
  }

  bool _canAdd(List<Account> accounts) {
    if (accounts.isEmpty) return false;
    if (_totalMinor <= 0) return false;
    if (_accountId == null) return false;
    if (_splitOn) return _split.validate(_totalMinor) == null;
    if (!_isTransfer) return true;
    return _toAccountId != null && _toAccountId != _accountId;
  }

  Future<void> _add() async {
    final minor = Money.parse(_amount.text, _currency);
    if (minor == null || minor <= 0 || _accountId == null) return;
    if (_isTransfer && (_toAccountId == null || _toAccountId == _accountId)) {
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final txn = Txn(
      id: const Uuid().v4(),
      type: _mode.txnType,
      amountMinor: minor,
      date: _date,
      accountId: _accountId!,
      toAccountId: _isTransfer ? _toAccountId : null,
      categoryId: _mode == CaptureMode.expense ? _categoryId : null,
      note: _note.text.trim(),
      createdAt: ref.read(clockProvider)(),
    );
    final settle = _settle;
    final splitOn = _splitOn;
    final List<Txn> txns;
    if (splitOn) {
      final plan = _split.plan(minor);
      txns = plan.toTxns(
        base: txn,
        counterparty: PeopleLedger.counterpartyLabel(
          ref.read(appDataProvider).requireValue,
          plan.people,
        ),
        newId: () => const Uuid().v4(),
      );
    } else if (settle != null) {
      txns = SettleMatch.apply(
        base: txn,
        s: settle,
        newId: () => const Uuid().v4(),
      );
    } else {
      txns = [txn];
    }
    await ref
        .read(appDataProvider.notifier)
        .addTxnsForNotice(txns, widget.notice.id);
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          settle != null
              ? 'Settlement with ${settle.position.name} recorded.'
              : splitOn
              ? 'Split transaction added.'
              : _isTransfer
              ? 'Transfer added.'
              : 'Transaction added.',
        ),
      ),
    );
  }

  Future<void> _dismiss() async {
    final navigator = Navigator.of(context);
    await ref.read(appDataProvider.notifier).dismissNotice(widget.notice.id);
    navigator.pop();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(
      () => _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appDataProvider).requireValue;
    final accounts = data.activeAccounts;
    final categories = data.categories;
    final currency = _currency;
    final suggestions = _suggestions(data);
    _fillDefaults(accounts);
    final sameAccount =
        _isTransfer && _toAccountId != null && _toAccountId == _accountId;

    final c = SuiteColors.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                0,
                AppSpacing.gutter,
                AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(currency),
                  const SizedBox(height: AppSpacing.mdl),
                  CapturedRawText(text: widget.notice.rawText),
                  const SizedBox(height: AppSpacing.mdl),
                  CaptureModeSelector(
                    mode: _mode,
                    // A settlement only makes sense in the direction it was
                    // chosen for, so a new mode starts from no person.
                    onChanged: (m) => setState(() {
                      _mode = m;
                      _settle = null;
                    }),
                  ),
                  if (_transferSuggested) ...[
                    const SizedBox(height: AppSpacing.smd),
                    const _TransferHintLine(),
                  ],
                  const SizedBox(height: AppSpacing.mdl),
                  AppTextField(
                    controller: _amount,
                    label: 'Amount',
                    prefixText: Money.prefix(currency),
                    suffixText: Money.suffix(currency),
                    clearable: false,
                    errorText: Money.inputError(_amount.text, currency),
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: currency.digits > 0,
                    ),
                    textStyle: AppTextStyles.numberMedium.copyWith(
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.smd),
                  AppTextField(
                    controller: _note,
                    label: 'Purpose / note',
                    hint: 'What was this for?',
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: AppSpacing.smd),
                  _DateField(
                    label: 'Date',
                    value: DateFormat.yMMMd().add_jm().format(_date),
                    onTap: _pickDate,
                  ),
                  const SizedBox(height: AppSpacing.smd),
                  ..._accountFields(accounts, sameAccount),
                  if (suggestions.isNotEmpty && !_splitOn) ...[
                    const SizedBox(height: AppSpacing.mdl),
                    _Panel(
                      child: SettleSuggestionPicker(
                        suggestions: suggestions,
                        selectedKey: _settle?.position.key,
                        amountMinor: Money.parse(_amount.text, _currency),
                        currency: currency,
                        onChanged: (s) => setState(() => _settle = s),
                      ),
                    ),
                  ],
                  if (_mode == CaptureMode.expense &&
                      !_settlesWhole &&
                      !_splitOn) ...[
                    const SizedBox(height: AppSpacing.smd),
                    CategoryPicker(
                      categories: categories,
                      value: _categoryId,
                      onChanged: (v) => setState(() => _categoryId = v),
                    ),
                  ],
                  if (_mode == CaptureMode.expense && _settle == null) ...[
                    const SizedBox(height: AppSpacing.smd),
                    _Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Split this payment',
                              style: AppTextStyles.h4.copyWith(
                                color: c.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              'Share it with people or across categories — '
                              'only your share counts as your spending',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                            value: _isSplit,
                            onChanged: (v) => setState(() {
                              _isSplit = v;
                              if (v) {
                                _split.start(
                                  totalMinor: _totalMinor,
                                  categoryId: _categoryId,
                                );
                              }
                            }),
                          ),
                          if (_splitOn) ...[
                            Divider(height: AppSpacing.lg, color: c.hairline),
                            CaptureSplitSection(
                              draft: _split,
                              totalMinor: _totalMinor,
                              categories: categories,
                              // Rows only ever hold ids the person picker
                              // just registered.
                              nameFor: (id) => data.personById(id)!.name,
                              currency: currency,
                              onAddPerson: _addPerson,
                              onChanged: () => setState(() {}),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (accounts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.md),
                      child: AppBanner(
                        kind: BannerKind.warning,
                        title: 'Add an account first to save this.',
                      ),
                    ),
                  if (_isTransfer && accounts.length < 2)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.md),
                      child: AppBanner(
                        kind: BannerKind.warning,
                        title:
                            'A transfer needs two accounts — add the one the '
                            'money went into (for example Cash).',
                      ),
                    ),
                ],
              ),
            ),
          ),
          BottomActionBar(
            // Dismiss sits on the left as the quiet way out, so the primary
            // keeps the width its longest label ("Record settlement") needs.
            summary: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _dismiss,
                style: TextButton.styleFrom(
                  minimumSize: const Size(64, AppSpacing.buttonHeight),
                  foregroundColor: c.textPrimary,
                ),
                child: const Text('Dismiss'),
              ),
            ),
            primary: VaultButton(
              isFullWidth: false,
              onPressed: _canAdd(accounts) ? _add : null,
              label: _settle != null
                  ? 'Record settlement'
                  : _splitOn
                  ? 'Add split'
                  : _isTransfer
                  ? 'Add transfer'
                  : 'Add transaction',
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _accountFields(List<Account> accounts, bool sameAccount) {
    if (!_isTransfer) {
      return [
        AccountPicker(
          label: 'Account',
          accounts: accounts,
          value: _accountId,
          onChanged: (v) => setState(() => _accountId = v),
        ),
      ];
    }
    return [
      AccountPicker(
        label: 'From account',
        accounts: accounts,
        value: _accountId,
        onChanged: (v) => setState(() => _accountId = v),
      ),
      const SizedBox(height: AppSpacing.md),
      AccountPicker(
        label: 'To account',
        accounts: accounts,
        value: _toAccountId,
        errorText: sameAccount ? 'Pick a different account' : null,
        onChanged: (v) => setState(() => _toAccountId = v),
      ),
    ];
  }

  Widget _header(Currency currency) {
    final cand = _candidate;
    final c = SuiteColors.of(context);
    final title = cand == null
        ? 'Fill in this one yourself'
        : '${_mode.label} · ${Money.format(cand.amountMinor, currency)}';
    return Row(
      children: [
        IconBadge(
          size: 44,
          icon: switch (_mode) {
            CaptureMode.expense => Icons.north_east_rounded,
            CaptureMode.income => Icons.south_west_rounded,
            CaptureMode.transfer => Icons.swap_horiz_rounded,
          },
          color: _mode == CaptureMode.income ? c.positive : c.accent,
        ),
        const SizedBox(width: AppSpacing.smd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyles.h3.copyWith(
                  color: c.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                cand == null
                    ? "Budgetly couldn't read an amount here — type it below."
                    : cand.merchant ?? 'Detected from your bank alert',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A hairline-edged group inside the sheet, for an optional decision (settle,
/// split) that sits apart from the plain fields.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.smd,
        AppSpacing.md,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

/// A read-only field that opens a picker: looks like the text fields around it.
class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: Icon(
              Icons.event_outlined,
              size: 20,
              color: c.textSecondary,
            ),
          ),
          child: Text(
            value,
            style: AppTextStyles.body.copyWith(color: c.textPrimary),
          ),
        ),
      ),
    );
  }
}

/// Why the sheet opened on Transfer. Says it is a guess, so overriding it feels
/// allowed.
class _TransferHintLine extends StatelessWidget {
  const _TransferHintLine();

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 18, color: c.info),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            'Looks like a cash withdrawal — your money moved between your own '
            'accounts. Change it above if not.',
            style: AppTextStyles.bodySmall.copyWith(color: c.textSecondary),
          ),
        ),
      ],
    );
  }
}
