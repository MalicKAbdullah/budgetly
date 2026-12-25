import 'package:core_lock/core_lock.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/router.dart';

class BudgetlyApp extends ConsumerWidget {
  const BudgetlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(homeWidgetSyncProvider);
    ref.watch(captureAvailabilitySyncProvider);
    final appearance = ref.watch(appearanceProvider);
    final router = ref.watch(routerProvider);
    final lock = ref.watch(lockControllerProvider);
    return ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => MaterialApp.router(
        title: 'Budgetly',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(Brightness.light, accent: AppAccents.budgetly),
        darkTheme: AppTheme.build(Brightness.dark, accent: AppAccents.budgetly),
        themeMode: appearance.mode,
        routerConfig: router,
        // App-lock cover sits above the router; the navigator stays mounted
        // underneath so unlocking restores exactly where the user was.
        builder: (context, child) => AppLockGate(
          controller: lock,
          appMark: const SuiteAppIcon(app: SuiteApp.budgetly, size: 64),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
