import 'dart:convert';

import 'package:budgetly/src/core/data/app_data.dart';
import 'package:budgetly/src/core/models/account.dart';
import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/router.dart';
import 'package:budgetly/src/core/security/key_derivation.dart';
import 'package:budgetly/src/features/backup/backup_codec.dart';
import 'package:budgetly/src/features/currency/currency_screen.dart';
import 'package:budgetly/src/features/currency/onboarding_screen.dart';
import 'package:budgetly/src/features/statement/statement_pdf_service.dart';
import 'package:budgetly/src/features/transactions/txn_editor_screen.dart';
import 'package:core_crypto/core_crypto.dart';
import 'package:core_theme/core_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'support/memory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final jpy = Currencies.byCode('JPY');
  final usd = Currencies.byCode('USD');
  const alert = 'PKR 500.00 has been debited at 20:15 on 03-Oct-2026';

  late MemoryVaultFile vault;
  late FakeCaptureService capture;

  setUp(() {
    vault = MemoryVaultFile();
    capture = FakeCaptureService();
  });

  List<Override> overrides() => [
    vaultFileProvider.overrideWithValue(vault),
    vaultWorkerProvider.overrideWithValue(<R>(work) async => work()),
    secureStorageProvider.overrideWithValue(MemorySecureStorage()),
    captureServiceProvider.overrideWithValue(capture),
  ];

  Future<ProviderContainer> open([AppData? seed]) async {
    final container = ProviderContainer(overrides: overrides());
    addTearDown(container.dispose);
    if (seed != null) {
      await container.read(budgetlyStoreProvider).save(seed);
    }
    return container;
  }

  group('data written without a currency', () {
    test('is read as rupees', () {
      final data = AppData.fromJson(const {'schemaVersion': 1});
      expect(data.currency, Currencies.pkr);
    });

    test('keeps the currency it names', () {
      expect(AppData.fromJson(const {'currencyCode': 'JPY'}).currency, jpy);
    });

    test('a backup without it restores as rupees', () async {
      const cipher = CipherService();
      final salt = await cipher.generateSalt();
      final key = Uint8List(32);
      final payload = await cipher.encrypt(
        plaintext: jsonEncode({'schemaVersion': 1}),
        keyBytes: Uint8List(32),
        salt: salt,
      );
      final container = await open();
      final codec = BackupCodec(
        keyDerivation: _FixedKey(key),
        cipher: container.read(cipherServiceProvider),
      );
      final data = await codec.decode(
        raw: jsonEncode({
          'formatVersion': 1,
          'salt': base64Encode(salt),
          'nonce': base64Encode(payload.nonce),
          'ciphertext': base64Encode(payload.ciphertext),
        }),
        passphrase: 'correct horse',
      );
      expect(data.currency, Currencies.pkr);
    });
  });

  test(
    'a backup is marked newer only when old readers would misread it',
    () async {
      final codec = BackupCodec(
        keyDerivation: _FixedKey(Uint8List(32)),
        cipher: const CipherService(),
      );
      for (final (code, version) in [
        ('PKR', 1),
        ('USD', 1),
        ('JPY', 2),
        ('KWD', 2),
      ]) {
        final raw = await codec.encode(
          data: AppData(currency: Currencies.byCode(code)),
          passphrase: 'correct horse',
          createdAt: DateTime(2026),
        );
        expect((jsonDecode(raw) as Map)['formatVersion'], version);
        final back = await codec.decode(raw: raw, passphrase: 'correct horse');
        expect(back.currency.code, code);
      }
    },
  );

  test('a new owner has no dataset until a currency is chosen', () async {
    final container = await open();
    final sub = container.listen(appDataProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(sub.read().hasValue, isFalse);
    expect(vault.writes, 0);

    await container.read(appDataProvider.notifier).start(jpy);
    expect(sub.read().requireValue.currency, jpy);
    expect(vault.writes, 1);
  });

  test('switching is one vault write that keeps queued alerts', () async {
    final container = await open(AppData(currency: Currencies.pkr));
    await container.read(appDataProvider.future);
    capture.queue = [alert];
    final notifier = container.read(appDataProvider.notifier);
    await notifier.ingestNativeQueue();
    final writes = vault.writes;

    await notifier.changeCurrency(usd);

    expect(vault.writes, writes + 1);
    final data = container.read(appDataProvider).requireValue;
    expect(data.currency, usd);
    expect(data.capturedNotices, hasLength(1));
    // Kept, but not offered while the currency cannot read them.
    expect(container.read(pendingNoticesProvider), isEmpty);

    await notifier.changeCurrency(Currencies.pkr);
    expect(container.read(pendingNoticesProvider), hasLength(1));
  });

  test('a switch that cannot be written changes nothing', () async {
    final container = await open(AppData(currency: usd));
    await container.read(appDataProvider.future);
    vault.failWrites = true;
    await expectLater(
      container.read(appDataProvider.notifier).changeCurrency(jpy),
      throwsStateError,
    );
    expect(container.read(appDataProvider).requireValue.currency, usd);
  });

  test('alerts are left alone outside rupees', () async {
    capture.queue = [alert];
    final container = await open(AppData(currency: usd));
    container.listen(captureAvailabilitySyncProvider, (_, _) {});
    final data = await container.read(appDataProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(data.capturedNotices, isEmpty);
    expect(capture.available, isFalse);
  });

  test('the statement prints a code when no font has the symbol', () async {
    final font = TtfParser(
      await rootBundle.load('packages/core_theme/fonts/MonaSans-Regular.ttf'),
    );
    String printed(String code) =>
        StatementPdfService.printable(Currencies.byCode(code), font).symbol;
    expect(printed('USD'), r'$');
    expect(printed('PKR'), 'Rs');
    expect(printed('JPY'), '¥');
    expect(printed('EUR'), '€');
    expect(printed('SAR'), 'SAR');
    expect(printed('KWD'), 'KWD');
  });

  group('screens at 360dp with text at twice the size', () {
    Future<ProviderContainer> pump(
      WidgetTester tester,
      Widget screen,
      Brightness brightness, {
      AppData? seed,
    }) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = await open(seed);
      if (seed != null) await container.read(appDataProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.build(brightness, accent: AppAccents.budgetly),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: screen,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    for (final brightness in Brightness.values) {
      testWidgets('onboarding preselects the region (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.localeTestValue = const Locale('en', 'KW');
        addTearDown(tester.platformDispatcher.clearLocaleTestValue);
        await pump(tester, const OnboardingScreen(), brightness);
        expect(tester.takeException(), isNull);
        expect(find.text('Use KWD'), findsOneWidget);
      });

      testWidgets('the currency list lays out (${brightness.name})', (
        tester,
      ) async {
        await pump(
          tester,
          const CurrencyScreen(),
          brightness,
          seed: AppData(currency: usd),
        );
        await tester.enterText(find.byType(TextField), 'dinar');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Kuwaiti Dinar'), findsOneWidget);
      });
    }

    testWidgets('switching says nothing is converted before doing it', (
      tester,
    ) async {
      final container = await pump(
        tester,
        const CurrencyScreen(),
        Brightness.light,
        seed: AppData(currency: usd, savingsTargetMinor: 125040),
      );
      await tester.enterText(find.byType(TextField), 'JPY');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('JPY (¥)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('JPY (¥)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('JPY (¥)'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Amounts are not converted'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(r'Savings target: $1,250.40 → ¥1,250'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(container.read(appDataProvider).requireValue.currency, usd);

      await tester.tap(find.text('Round and switch'));
      await tester.pumpAndSettle();
      final data = container.read(appDataProvider).requireValue;
      expect(data.currency, jpy);
      expect(data.savingsTargetMinor, 1250);
      await tester.pump(const Duration(seconds: 6));
    });
  });

  testWidgets('a German phone types and reads amounts its own way', (
    tester,
  ) async {
    Money.useLocale('de_DE');
    addTearDown(() => Money.useLocale('en_US'));
    final container = await open(
      AppData(
        currency: usd,
        accounts: [
          Account(
            id: 'a',
            name: 'Bank',
            type: AccountType.bank,
            createdAt: DateTime(2026),
          ),
        ],
      ),
    );
    await container.read(appDataProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.build(Brightness.light, accent: AppAccents.budgetly),
          home: const TxnEditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(r'$'), findsOneWidget);

    final amount = find.byType(TextField).first;
    await tester.enterText(amount, '12.50');
    await tester.pumpAndSettle();
    expect(
      find.text('Not a number here. Write it like 1.234,50.'),
      findsOneWidget,
    );
    await tester.enterText(amount, '1.250,50');
    await tester.pumpAndSettle();
    expect(find.textContaining('Not a number'), findsNothing);
  });

  testWidgets('a new install opens on onboarding', (tester) async {
    final container = ProviderContainer(
      overrides: [
        ...overrides(),
        needsOnboardingOnLaunchProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    expect(router.routeInformationProvider.value.uri.path, '/onboarding');
  });
}

class _FixedKey implements IKeyDerivation {
  _FixedKey(this.key);
  final Uint8List key;

  @override
  Future<Uint8List> deriveKey({
    required String passphrase,
    required Uint8List salt,
  }) async => Uint8List.fromList(key);
}
