import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/router.dart';
import 'package:budgetly/src/core/storage/budgetly_store.dart';
import 'package:core_update/core_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'memory.dart';

final class _NoUpdates implements IUpdateService {
  @override
  Future<UpdateCheck> check() async => const UpToDate();

  @override
  Future<bool> openDownload(UpdateInfo info) async => false;
}

/// The app's real router, providers and store over an in-memory vault.
final class AppHarness {
  AppHarness._(this._tester);

  final WidgetTester _tester;
  final MemoryVaultFile file = MemoryVaultFile();
  final MemorySecureStorage storage = MemorySecureStorage();
  late final ProviderContainer _container;
  late final GoRouter router;

  List<Override> _overrides() => [
    vaultFileProvider.overrideWithValue(file),
    secureStorageProvider.overrideWithValue(storage),
    vaultWorkerProvider.overrideWithValue(<R>(work) async => work()),
    captureServiceProvider.overrideWithValue(FakeCaptureService()),
    updateServiceProvider.overrideWithValue(_NoUpdates()),
  ];

  BudgetlyStore _store(ProviderContainer container) =>
      container.read(budgetlyStoreProvider);

  /// What a fresh launch would read back from the vault.
  Future<AppData> stored() async => (await _store(_container).load())!;

  /// Opens a tab directly, and any other page on top of the Activity tab so
  /// that saving has somewhere to go back to.
  Future<void> open(String location) async {
    if (location == '/transactions' || location == '/budgets') {
      router.go(location);
    } else {
      router.go('/transactions');
      await _tester.pumpAndSettle();
      router.push(location);
    }
    await _tester.pumpAndSettle();
  }
}

/// A widget test over [seed], opened at [location] with the clock at [now].
void appTest(
  String description, {
  required AppData seed,
  required String location,
  DateTime Function()? now,
  required Future<void> Function(WidgetTester tester, AppHarness app) body,
}) {
  testWidgets(description, (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final app = AppHarness._(tester);
    final overrides = [
      ...app._overrides(),
      if (now != null) clockProvider.overrideWithValue(now),
    ];
    app._container = ProviderContainer(overrides: overrides);
    addTearDown(app._container.dispose);
    await app._store(app._container).save(seed);
    // Every screen is reached after the vault has loaded.
    await app._container.read(appDataProvider.future);
    app.router = app._container.read(routerProvider);
    app.router.go('/transactions');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app._container,
        child: MaterialApp.router(routerConfig: app.router),
      ),
    );
    await app.open(location);

    await body(tester, app);

    // Run out the auto-backup debounce so no timer outlives the test.
    await tester.pump(const Duration(seconds: 6));
  });
}

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The editable field of the text field labelled [label].
Finder field(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(TextField));

/// An amount as it reads on screen, whether plain text or `AmountText` (which
/// sets the symbol off with a thin space). Matches the whole figure only.
Finder figure(int minor, [Currency currency = Currencies.pkr]) {
  final written = RegExp.escape(
    Money.format(minor, currency),
  ).replaceAll(' ', r'\s');
  return find.textContaining(RegExp('$written(?![0-9,.])'), findRichText: true);
}
