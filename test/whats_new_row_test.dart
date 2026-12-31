import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/store_build.dart';
import 'package:budgetly/src/features/settings/settings_screen.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_update/core_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/memory.dart';

/// Run plain, and with `--dart-define=OFFLYNE_STORE=fdroid`.
void main() {
  testWidgets("Settings opens What's new, above the update check", (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 4000);
    addTearDown(tester.view.reset);
    final appearance = await AppearanceController.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultFileProvider.overrideWithValue(MemoryVaultFile()),
          vaultWorkerProvider.overrideWithValue(<R>(work) async => work()),
          secureStorageProvider.overrideWithValue(MemorySecureStorage()),
          captureServiceProvider.overrideWithValue(FakeCaptureService()),
          appearanceProvider.overrideWithValue(appearance),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.text("What's new");
    expect(find.text('Changes in each version'), findsOneWidget);
    if (!kStoreBuild) {
      expect(
        tester.getTopLeft(row).dy,
        lessThan(tester.getTopLeft(find.text('Check for updates')).dy),
      );
    }

    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(WhatsNewScreen), findsOneWidget);
    expect(find.text('Version 0.28.2'), findsOneWidget);
    expect(
      find.text('Editing a transaction keeps its savings settings.'),
      findsOneWidget,
    );
  });
}
