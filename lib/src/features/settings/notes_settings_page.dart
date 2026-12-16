import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zero_trust_core/zero_trust_core.dart';

import '../export/presentation/export_sheet.dart';
import '../keep_import/keep_import_flow.dart';
import '../other_import/other_apps_import_flow.dart';
import '../legacy_import/presentation/legacy_import.dart';
import '../templates/templates_views.dart';
import '../widgets/application/home_widget_sync_service.dart';
import '../widgets/application/widget_details_controller.dart';

import 'package:zerotrust_notes/l10n/l10n.dart';

/// The shared Zero-Trust settings screen, plus Notes' own settings (on the
/// home, under the app's name) and its imports and exports (on the Backup
/// page). Search finds all of them.
class NotesSettingsPage extends ConsumerWidget {
  const NotesSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final importPending = ref.watch(legacyImportPendingProvider).value ?? false;
    final widgetDetails = ref.watch(widgetDetailsProvider).value ?? false;
    return ZtSettingsPage(
      onSignedOut: () =>
          Navigator.of(context).popUntil((route) => route.isFirst),
      showSyncStatus: true,
      privacyPolicyUrl: Uri.parse('https://zerotrust.bz/privacy/'),
      termsUrl: Uri.parse('https://zerotrust.bz/terms/'),
      supportUrl: Uri.parse('https://zerotrust.bz/support/'),
      groups: [
        ZtSettingsGroup(
          id: 'notes',
          icon: Icons.sticky_note_2_outlined,
          title: ref.watch(ztAppConfigProvider).displayName,
          // Two settings: shown on the settings home itself.
          inline: true,
          rows: [
            ZtSettingsRow.tile(
              ListTile(
                key: const Key('settings_templates'),
                leading: const Icon(Icons.dashboard_customize_outlined),
                title: Text(context.l10n.templates),
                subtitle: Text(context.l10n.templatesSubtitle),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TemplatesPage(),
                  ),
                ),
              ),
            ),
            if (HomeWidgetSyncService.isSupported)
              ZtSettingsRow.tile(
                SwitchListTile(
                  secondary: const Icon(Icons.widgets_outlined),
                  title: Text(context.l10n.widgetDetails),
                  subtitle: Text(context.l10n.widgetDetailsBody),
                  value: widgetDetails,
                  onChanged: (v) =>
                      ref.read(widgetDetailsProvider.notifier).set(v),
                ),
              ),
          ],
        ),
      ],
      backupRows: [
        ZtSettingsRow.tile(
          ListTile(
            leading: const Icon(Icons.ios_share),
            title: Text(context.l10n.exportAll),
            subtitle: Text(context.l10n.exportFormats),
            onTap: () => showExportSheet(context),
          ),
        ),
        ZtSettingsRow.tile(
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: Text(context.l10n.importFromKeep),
            subtitle: Text(context.l10n.keepSubtitle),
            onTap: () => showKeepImportFlow(context, ref),
          ),
        ),
        ZtSettingsRow.tile(
          ListTile(
            leading: const Icon(Icons.drive_folder_upload_outlined),
            title: Text(context.l10n.importFromOtherApps),
            subtitle: Text(context.l10n.otherAppsSubtitle),
            onTap: () => showOtherAppsImportFlow(context, ref),
          ),
        ),
        if (importPending)
          ZtSettingsRow.tile(
            ListTile(
              leading: const Icon(Icons.move_down_outlined),
              title: Text(context.l10n.importOldVault),
              subtitle: Text(context.l10n.importOldVaultSub),
              onTap: () async {
                final count = await showLegacyImportDialog(context);
                if (count == null || !context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(context.l10n.importedNotes(count))),
                );
              },
            ),
          ),
      ],
    );
  }
}
