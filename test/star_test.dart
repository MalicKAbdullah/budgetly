import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/models/captured_notice.dart';
import 'package:budgetly/src/core/models/category.dart';
import 'package:budgetly/src/core/models/txn.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/store_build.dart';
import 'package:budgetly/src/features/dashboard/dashboard_screen.dart';
import 'package:budgetly/src/features/dashboard/star_ready_provider.dart';
import 'package:budgetly/src/features/settings/settings_screen.dart';
import 'package:core_star/core_star.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_update/core_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/memory.dart';

const _title = 'Budgetly is free, with no ads or tracking.';

class _Updates implements IUpdateService {
  _Updates(this.result);
  final UpdateCheck result;
  @override
  Future<UpdateCheck> check() async => result;
  @override
  Future<bool> openDownload(UpdateInfo info) async => true;
}

class _MemoryStarStore implements StarStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
}

const _update = UpdateAvailable(
  UpdateInfo(
    version: '9.9.9',
    notes: '',
    downloadUrl: 'https://example.test/app.apk',
    releaseUrl: 'https://example.test/release',
  ),
);

// The Dashboard reads the wall clock, so the data is dated around it.
final _now = DateTime.now();
final _today = DateTime(_now.year, _now.month, _now.day);
final _lastMonth = DateTime(_now.year, _now.month - 1, 10);

Txn _expense(String id, DateTime recorded, {int amountMinor = 1000}) => Txn(
  id: id,
  type: TxnType.expense,
  amountMinor: amountMinor,
  date: recorded,
  accountId: 'cash',
  categoryId: 'food',
  createdAt: recorded,
);

/// Transactions recorded on two days, one of them this month.
final _inUse = [_expense('a', _lastMonth), _expense('b', _today)];

AppData _data({
  List<Txn>? txns,
  int budgetMinor = 0,
  int openingMinor = 100000,
  int savingsTargetMinor = 0,
  List<CapturedNotice> pending = const [],
}) => AppData(
  currency: Currencies.pkr,
  accounts: [
    Account(
      id: 'cash',
      name: 'Cash',
      type: AccountType.cash,
      openingBalanceMinor: openingMinor,
      createdAt: _lastMonth,
    ),
  ],
  categories: [
    Category(
      id: 'food',
      name: 'Food',
      monthlyBudgetMinor: budgetMinor,
      createdAt: _lastMonth,
    ),
  ],
  txns: txns ?? _inUse,
  savingsTargetMinor: savingsTargetMinor,
  capturedNotices: pending,
);

void main() {
  late List<Uri> opened;
  late UpdateCheck update;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    opened = [];
    update = const UpToDate();
  });

  Future<ProviderContainer> start(
    WidgetTester tester,
    AppData data, {
    Widget screen = const DashboardScreen(),
  }) async {
    // Wide because the test font draws every glyph a full em wide, and tall so
    // that every row is built.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 4000);
    addTearDown(tester.view.reset);
    final appearance = await AppearanceController.load();
    final container = ProviderContainer(
      overrides: [
        vaultFileProvider.overrideWithValue(MemoryVaultFile()),
        vaultWorkerProvider.overrideWithValue(<R>(work) async => work()),
        secureStorageProvider.overrideWithValue(MemorySecureStorage()),
        captureServiceProvider.overrideWithValue(FakeCaptureService()),
        appearanceProvider.overrideWithValue(appearance),
        updateServiceProvider.overrideWithValue(_Updates(update)),
        starPromptProvider.overrideWith(
          (ref) => StarPrompt(
            const StarProject(
              appName: 'Budgetly',
              owner: 'MalicKAbdullah',
              repo: 'budgetly',
            ),
            store: _MemoryStarStore(),
            installTime: () async => DateTime(2000),
            launch: (link) async {
              opened.add(link);
              return true;
            },
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(budgetlyStoreProvider).save(data);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => screen)],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  /// Lets the auto-backup debounce fire so no timer outlives the test.
  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 6));

  group('ready for the star card', () {
    testWidgets('with transactions recorded on two days', (tester) async {
      final container = await start(tester, _data());
      expect(container.read(starReadyProvider(_today)), isTrue);
      expect(find.text(_title), findsOneWidget);
      await drain(tester);
    });

    for (final (name, data) in [
      ('before the first transaction', _data(txns: [])),
      (
        'with everything recorded on one day',
        _data(txns: [_expense('a', _today), _expense('b', _today)]),
      ),
      (
        'with nothing recorded this month',
        _data(
          txns: [
            _expense('a', _lastMonth),
            _expense('b', _lastMonth.add(const Duration(days: 1))),
          ],
        ),
      ),
      ('while a budget needs watching', _data(budgetMinor: 1100)),
      ('while the month is over budget', _data(budgetMinor: 500)),
      ('while savings are dipped into', _data(savingsTargetMinor: 100000000)),
      (
        'while a captured alert waits',
        _data(
          pending: [
            CapturedNotice(
              id: 'n',
              rawText: 'Rs 500 debited',
              capturedAt: _now,
            ),
          ],
        ),
      ),
    ]) {
      testWidgets('not $name', (tester) async {
        final container = await start(tester, data);
        expect(container.read(starReadyProvider(_today)), isFalse);
        expect(find.text(_title), findsNothing);
        await drain(tester);
      });
    }

    testWidgets('not beside the update banner', (tester) async {
      update = _update;
      await start(tester, _data());
      // The test font draws every glyph a full em wide, which can overflow the
      // shared banner's button row.
      tester.takeException();
      // A store build has no banner to yield to.
      expect(find.text(_title), kStoreBuild ? findsOneWidget : findsNothing);
      if (!kStoreBuild) {
        await tester.tap(find.text('Remind later'));
        await tester.pumpAndSettle();
        expect(find.text(_title), findsOneWidget);
      }
      await drain(tester);
    });
  });

  testWidgets('Settings has the row, opening this repository', (tester) async {
    await start(tester, _data(), screen: const SettingsScreen());
    await tester.tap(find.text('Star on GitHub'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://github.com/MalicKAbdullah/budgetly')]);
    await drain(tester);
  });
}
