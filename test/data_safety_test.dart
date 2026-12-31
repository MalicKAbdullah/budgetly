import 'dart:convert';
import 'dart:typed_data';

import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/person.dart';
import 'package:budgetly/src/core/models/recurring_template.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/security/key_derivation.dart';
import 'package:core_backup/core_backup.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory.dart';

final class _Folder implements IBackupFolder {
  final Map<String, Uint8List> files = <String, Uint8List>{};

  @override
  Future<BackupFolderSelection?> pickFolder() async =>
      const BackupFolderSelection(uri: 'folder', name: 'Backups');

  @override
  Future<void> writeFile({
    required String folderUri,
    required String fileName,
    required Uint8List bytes,
  }) async => files[fileName] = bytes;
}

final class _FastKeys implements IKeyDerivation {
  @override
  Future<Uint8List> deriveKey({
    required String passphrase,
    required Uint8List salt,
  }) async => Uint8List.fromList(
    List.generate(32, (i) => passphrase.codeUnitAt(i % passphrase.length)),
  );
}

final _created = DateTime(2026, 1, 1);

final _seed = AppData(
  currency: Currencies.pkr,
  accounts: [
    Account(
      id: 'cash',
      name: 'Cash',
      type: AccountType.cash,
      createdAt: _created,
    ),
  ],
);

Txn _txn(String id, {String counterparty = '', int reimbursable = 0}) => Txn(
  id: id,
  type: TxnType.expense,
  amountMinor: 5000,
  date: _created,
  accountId: 'cash',
  counterparty: counterparty,
  reimbursableMinor: reimbursable,
  createdAt: _created,
);

void main() {
  late MemoryVaultFile vault;
  late _Folder folder;
  late ProviderContainer container;

  Future<void> load() async {
    vault = MemoryVaultFile();
    folder = _Folder();
    container = ProviderContainer(
      overrides: [
        vaultFileProvider.overrideWithValue(vault),
        secureStorageProvider.overrideWithValue(MemorySecureStorage()),
        vaultWorkerProvider.overrideWithValue(<R>(work) async => work()),
        captureServiceProvider.overrideWithValue(FakeCaptureService()),
        backupFolderProvider.overrideWithValue(folder),
        keyDerivationProvider.overrideWithValue(_FastKeys()),
        clockProvider.overrideWithValue(() => DateTime(2026, 7, 15)),
      ],
    );
    addTearDown(container.dispose);
    await container.read(budgetlyStoreProvider).save(_seed);
    await container.read(appDataProvider.future);
  }

  Future<AppData> stored() async =>
      (await container.read(budgetlyStoreProvider).load())!;

  testWidgets('a configured auto-backup follows a burst of edits with one '
      'backup that holds them all', (tester) async {
    await load();
    final service = container.read(autoBackupServiceProvider);
    await service.pickFolder();
    await service.setPassphrase('long enough');
    await service.setInterval(BackupInterval.daily);
    final notifier = container.read(appDataProvider.notifier);

    await notifier.saveTxn(_txn('a'));
    await tester.pump(const Duration(seconds: 4));
    await notifier.saveTxn(_txn('b'));
    await tester.pump(const Duration(seconds: 4));
    expect(folder.files, isEmpty);
    await tester.pump(const Duration(seconds: 2));

    final restored = await container
        .read(backupCodecProvider)
        .decode(
          raw: utf8.decode(folder.files.values.single),
          passphrase: 'long enough',
        );
    expect(restored.txns.map((t) => t.id), ['a', 'b']);
  });

  testWidgets('restoring a backup replaces the vault and registers the people '
      'it names', (tester) async {
    await load();
    final notifier = container.read(appDataProvider.notifier);
    await notifier.saveTxn(_txn('local'));

    await notifier.importBackup(
      _seed.copyWith(
        txns: [_txn('theirs', counterparty: 'Ali', reimbursable: 2000)],
      ),
    );

    final data = await stored();
    expect(data.txns.single.id, 'theirs');
    expect(data.people.map((Person p) => p.name), ['Ali']);
    expect(data.txns.single.splits.single.personId, data.people.single.id);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('restoring a backup drops schedules that have no account', (
    tester,
  ) async {
    await load();
    final schedule = RecurringTemplate(
      id: 'orphan',
      type: TxnType.expense,
      amountMinor: 100,
      accountId: 'gone',
      interval: RecurringInterval.monthly,
      nextRunDate: DateTime(2027),
      createdAt: _created,
    );

    await container
        .read(appDataProvider.notifier)
        .importBackup(_seed.copyWith(recurringTemplates: [schedule]));

    expect((await stored()).recurringTemplates, isEmpty);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a currency change that cannot be written leaves the old '
      'currency on screen and on disk', (tester) async {
    await load();
    vault.failWrites = true;

    await expectLater(
      container
          .read(appDataProvider.notifier)
          .changeCurrency(Currencies.byCode('JPY')),
      throwsStateError,
    );

    expect(
      container.read(appDataProvider).requireValue.currency,
      Currencies.pkr,
    );
    expect((await stored()).currency, Currencies.pkr);
  });
}
