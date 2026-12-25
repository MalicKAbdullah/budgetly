import 'dart:async';

import 'package:budgetly/src/core/money/money.dart';

/// The app sets the phone's locale in `main`; tests run as an English phone
/// unless they set another.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Money.useLocale('en_US');
  await testMain();
}
