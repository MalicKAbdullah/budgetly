import 'dart:io';

import 'package:core_backup/core_backup.dart';
import 'package:core_lock/core_lock.dart';
import 'package:core_star/core_star.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_ui/core_ui.dart';
import 'package:core_update/core_update.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:budgetly/src/core/app_info.dart';
import 'package:budgetly/src/core/providers.dart';
import 'package:budgetly/src/core/store_build.dart';
import 'package:budgetly/src/features/backup/backup_codec.dart';
import 'package:budgetly/src/features/backup/restore_dialogs.dart';
import 'package:budgetly/src/features/capture/sms_parser.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(
      appDataProvider.select((a) => a.valueOrNull?.currency),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          AppSpacing.sm,
          AppSpacing.gutter,
          AppSpacing.xxl,
        ),
        children: [
          RowGroup(
            children: [
              AppearanceSetting(controller: ref.watch(appearanceProvider)),
            ],
          ),
          const _Section('Money'),
          RowGroup(
            children: [
              SettingsTile(
                icon: Icons.payments_outlined,
                title: 'Currency',
                subtitle: currency == null
                    ? null
                    : '${currency.name} (${currency.code})',
                onTap: currency == null
                    ? null
                    : () => context.push('/currency'),
              ),
              SettingsTile(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Accounts',
                subtitle: 'Cash, bank, wallets',
                onTap: () => context.push('/accounts'),
              ),
              SettingsTile(
                icon: Icons.people_outline_rounded,
                title: 'People',
                subtitle: 'Split expenses and settling up',
                onTap: () => context.push('/people'),
              ),
              SettingsTile(
                icon: Icons.savings_outlined,
                title: 'Savings',
                subtitle: 'What has to stay put, and the target',
                onTap: () => context.push('/savings'),
              ),
              SettingsTile(
                icon: Icons.repeat_rounded,
                title: 'Recurring',
                subtitle: 'Salary, rent, subscriptions',
                onTap: () => context.push('/recurring'),
              ),
              SettingsTile(
                icon: Icons.sms_outlined,
                title: 'Captured transactions',
                subtitle: currency == null || SmsParser.supports(currency)
                    ? 'Review bank/wallet alerts and history'
                    : 'History only: alerts are read in PKR',
                onTap: () => context.push('/capture'),
              ),
            ],
          ),
          const _AutoCaptureTile(),
          const _Section('Privacy & security'),
          AppLockSettings(controller: ref.watch(lockControllerProvider)),
          const _WidgetAmountsTile(),
          const _Section(
            'Automatic backup',
            subtitle:
                'Encrypted with your passphrase before it leaves Budgetly',
          ),
          VaultCard(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: AutoBackupSection(
              service: ref.watch(autoBackupServiceProvider),
              producer: ref.watch(budgetlyBackupProducerProvider),
              onRevealGate: () => confirmAppLockIdentity(
                context,
                ref.read(lockControllerProvider),
                reason: 'Show your backup passphrase',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.smd),
          VaultButton(
            label: 'Restore from backup',
            icon: Icons.settings_backup_restore_rounded,
            variant: VaultButtonVariant.secondary,
            onPressed: () => _restore(context, ref),
          ),
          const SizedBox(height: AppSpacing.sm),
          const _Footnote('Replaces all data with a .budgetlybackup file.'),
          const _Section(kStoreBuild ? 'About' : 'Updates and about'),
          RowGroup(
            children: [
              SettingsTile(
                icon: Icons.new_releases_rounded,
                title: "What's new",
                subtitle: 'Changes in each version',
                onTap: () => openWhatsNew(context, AppInfo.whatsNewAsset),
              ),
              if (!kStoreBuild) const UpdateCheckTile(),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          RowGroup(children: [StarTile(prompt: ref.watch(starPromptProvider))]),
          const SizedBox(height: AppSpacing.xl),
          const _About(),
        ],
      ),
    );
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final picked = await FilePicker.platform.pickFiles(withData: false);
    final path = picked?.files.single.path;
    if (path == null) return;
    if (!context.mounted) return;

    final passphrase = await askBackupPassphrase(context);
    if (passphrase == null || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final raw = await File(path).readAsString();
      final data = await ref
          .read(backupCodecProvider)
          .decode(raw: raw, passphrase: passphrase);
      if (!context.mounted) return;
      final confirm = await confirmReplaceAllData(
        context,
        accountCount: data.accounts.length,
        txnCount: data.txns.length,
        currency: data.currency,
        currentCurrency: ref.read(appDataProvider).requireValue.currency,
      );
      if (confirm) {
        await ref.read(appDataProvider.notifier).importBackup(data);
        messenger.showSnackBar(
          const SnackBar(content: Text('Backup restored.')),
        );
      }
    } on BackupException catch (e) {
      final msg = switch (e.error) {
        BackupError.wrongPassphrase => 'Wrong passphrase.',
        BackupError.unsupportedVersion =>
          'This backup is from a newer version.',
        BackupError.invalidFormat => 'That is not a valid Budgetly backup.',
      };
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not read the file.')),
      );
    }
  }
}

/// Auto-capture status: shows whether Budgetly has notification access and opens
/// the system settings to grant it. Android only — hidden elsewhere.
class _AutoCaptureTile extends ConsumerStatefulWidget {
  const _AutoCaptureTile();

  @override
  ConsumerState<_AutoCaptureTile> createState() => _AutoCaptureTileState();
}

class _AutoCaptureTileState extends ConsumerState<_AutoCaptureTile>
    with WidgetsBindingObserver {
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check after returning from the system settings screen.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final enabled = await ref.read(captureServiceProvider).isEnabled();
    if (mounted) setState(() => _enabled = enabled);
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.read(captureServiceProvider).supported) {
      return const SizedBox.shrink();
    }
    final currency = ref.watch(
      appDataProvider.select((a) => a.valueOrNull?.currency),
    );
    if (currency == null) return const SizedBox.shrink();
    if (!SmsParser.supports(currency)) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.smd),
        child: AppBanner(
          icon: Icons.notifications_off_outlined,
          title: 'Auto-capture is not available',
          message: SmsParser.unsupportedReason(currency),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.smd),
      child: RowGroup(
        children: [
          SettingsTile(
            icon: Icons.notifications_active_outlined,
            title: 'Auto-capture alerts',
            subtitle: _enabled
                ? 'Reading bank alerts on this device'
                : 'Needs notification access',
            trailing: Switch(
              value: _enabled,
              // Toggling either way just opens the system screen; Android
              // owns the actual grant. We re-read on resume.
              onChanged: (_) => ref.read(captureServiceProvider).openSettings(),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Check for updates on open" toggle + a manual "Check now" action, backed by
/// core_update. On by default; checking and downloading an update is the app's
/// only network use.
class UpdateCheckTile extends ConsumerStatefulWidget {
  const UpdateCheckTile({super.key});

  @override
  ConsumerState<UpdateCheckTile> createState() => _UpdateCheckTileState();
}

class _UpdateCheckTileState extends ConsumerState<UpdateCheckTile> {
  bool _checking = false;

  Future<void> _checkNow() async {
    setState(() => _checking = true);
    final result = await ref.read(updateServiceProvider).check();
    if (!mounted) return;
    setState(() => _checking = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(updateCheckMessage(result)),
        action: switch (result) {
          UpdateAvailable(:final info) => SnackBarAction(
            label: 'Update',
            onPressed: () => ref.read(updateServiceProvider).openDownload(info),
          ),
          UpToDate() || UpdateCheckFailed() => null,
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final autoCheck = ref.watch(updateAutoCheckProvider).valueOrNull ?? true;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsTile(
          icon: Icons.system_update_alt_rounded,
          title: 'Check for updates',
          subtitle: 'On open · nothing is uploaded',
          trailing: Switch(
            value: autoCheck,
            onChanged: (v) async {
              await ref
                  .read(secureStorageProvider)
                  .write(key: updateAutoCheckKey, value: v ? 'true' : 'false');
              ref.invalidate(updateAutoCheckProvider);
              ref.invalidate(updateCheckProvider);
            },
          ),
        ),
        const Divider(height: 1, indent: 68),
        SettingsTile(
          icon: Icons.refresh_rounded,
          title: 'Check now',
          trailing: _checking
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
          onTap: _checking ? null : _checkNow,
        ),
      ],
    );
  }
}

/// Privacy switch for the home-screen widgets: off shows a masked value so a
/// glance at the home screen never reveals amounts.
class _WidgetAmountsTile extends ConsumerWidget {
  const _WidgetAmountsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!Platform.isAndroid) return const SizedBox.shrink();
    final show = ref.watch(widgetShowAmountsProvider).valueOrNull;
    if (show == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.smd),
      child: RowGroup(
        children: [
          SettingsTile(
            icon: Icons.widgets_outlined,
            title: 'Amounts on widgets',
            subtitle: 'Off shows •••• instead',
            trailing: Switch(
              value: show,
              onChanged: (v) async {
                await ref.read(homeWidgetServiceProvider).writeShowAmounts(v);
                ref.invalidate(widgetShowAmountsProvider);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A settings section title with the suite's spacing above it.
class _Section extends StatelessWidget {
  const _Section(this.title, {this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg),
    child: SectionHeader(title: title, subtitle: subtitle),
  );
}

class _Footnote extends StatelessWidget {
  const _Footnote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: AppTextStyles.bodySmall.copyWith(
        color: SuiteColors.of(context).textTertiary,
      ),
    ),
  );
}

/// App identity, version, the privacy promise and the family endorsement.
class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    final c = SuiteColors.of(context);
    return Column(
      children: [
        const SuiteAppIcon(app: SuiteApp.budgetly, size: 56),
        const SizedBox(height: AppSpacing.smd),
        Text(
          'Budgetly',
          style: AppTextStyles.h3.copyWith(color: c.textPrimary),
        ),
        const SizedBox(height: AppSpacing.xxs),
        FutureBuilder<PackageInfo>(
          future: PackageInfo.fromPlatform(),
          builder: (context, snap) => Text(
            snap.hasData ? 'Version ${snap.data!.version}' : ' ',
            style: AppTextStyles.bodySmall.copyWith(color: c.textSecondary),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text(
            'Offline and private. Your records are encrypted on this device; '
            'backups are encrypted with your passphrase before they ever '
            'reach a folder or Drive.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: c.textSecondary),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        const SuiteEndorsement(),
      ],
    );
  }
}
