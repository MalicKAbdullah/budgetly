import 'package:core_theme/core_theme.dart';
import 'package:flutter/material.dart';

/// Asks before deleting [name]; [consequence] says what goes with it. True only
/// when the owner confirmed.
Future<bool> confirmDelete(
  BuildContext context, {
  required String name,
  required String consequence,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Delete $name?'),
      content: Text(consequence),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: FilledButton.styleFrom(
            backgroundColor: SuiteColors.of(dialogContext).negative,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
