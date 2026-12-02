import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zero_trust_core/zero_trust_core.dart';

import '../../notes/application/notes_providers.dart';
import '../legacy_notes_importer.dart';
import '../legacy_snapshot_codec.dart';
import 'package:zerotrust_notes/l10n/l10n.dart';

/// Overridable so tests can supply fake sources.
final legacySourcesProvider = Provider<List<LegacyNotesSource> Function(String userId)>(
  (ref) =>
      (userId) => [LocalFileLegacySource(userId), CloudSnapshotLegacySource(userId)],
);

final legacyImporterProvider = Provider<LegacyNotesImporter?>((ref) {
  // The store first: the engine must not open before earlier notes moved in.
  // Not `.value`, which keeps the last store and engine while locked.
  final store = switch (ref.watch(notesStoreProvider)) {
    AsyncData(:final value) => value,
    _ => null,
  };
  final engine = store == null
      ? null
      : switch (ref.watch(ztSyncEngineProvider)) {
          AsyncData(:final value) => value,
          _ => null,
        };
  // Notes from before the update belong to an account; notes kept on this
  // device only (no account) have none to bring in.
  final userId = ref.watch(ztVaultOwnerProvider);
  if (store == null || engine == null || userId == null || userId == ztLocalOwnerId) {
    return null;
  }
  return LegacyNotesImporter.forUser(
    userId,
    sources: ref.watch(legacySourcesProvider)(userId),
    engine: engine,
    ledger: store,
  );
});

/// Whether there are pre-update notes waiting to be imported.
final legacyImportPendingProvider = FutureProvider<bool>((ref) async {
  final importer = ref.watch(legacyImporterProvider);
  return importer != null && await importer.pendingSource() != null;
});

/// Asks for the old vault passphrase and imports. Returns the number of
/// notes imported, or null when cancelled.
Future<int?> showLegacyImportDialog(BuildContext context) =>
    showDialog<int>(context: context, builder: (_) => const _LegacyImportDialog());

class LegacyImportBanner extends ConsumerStatefulWidget {
  const LegacyImportBanner({super.key});

  @override
  ConsumerState<LegacyImportBanner> createState() => _LegacyImportBannerState();
}

class _LegacyImportBannerState extends ConsumerState<LegacyImportBanner> {
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(legacyImportPendingProvider).value ?? false;
    if (!pending || _hidden) return const SizedBox.shrink();
    return MaterialBanner(
      leading: const Icon(Icons.move_down_outlined),
      content: Text(context.l10n.legacyBanner),
      actions: [
        TextButton(
          onPressed: () => setState(() => _hidden = true),
          child: Text(context.l10n.later),
        ),
        FilledButton(
          onPressed: () async {
            final count = await showLegacyImportDialog(context);
            if (count == null || !context.mounted) return;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(context.l10n.importedNotes(count))));
          },
          child: Text(context.l10n.import),
        ),
      ],
    );
  }
}

class _LegacyImportDialog extends ConsumerStatefulWidget {
  const _LegacyImportDialog();

  @override
  ConsumerState<_LegacyImportDialog> createState() => _LegacyImportDialogState();
}

class _LegacyImportDialogState extends ConsumerState<_LegacyImportDialog> {
  final _passphrase = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final importer = ref.read(legacyImporterProvider);
    if (importer == null || _passphrase.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final count = await importer.run(_passphrase.text);
      ref.invalidate(legacyImportPendingProvider);
      // Notes never reads data under the account's legacy key, so drop it.
      ref.read(vaultControllerProvider.notifier).forgetLegacyKey();
      if (count > 0) ref.read(ztSyncControllerProvider.notifier).syncNow();
      if (mounted) Navigator.pop(context, count);
    } on WrongLegacyPassphrase {
      if (mounted) setState(() => _error = context.l10n.legacyWrongPass);
    } on SnapshotIntegrityException {
      if (mounted) {
        setState(() => _error = context.l10n.legacyIntegrity);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.importFailedConnection);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.legacyTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.legacyExplain),
          const SizedBox(height: 16),
          TextField(
            controller: _passphrase,
            decoration: InputDecoration(labelText: context.l10n.legacyPassLabel, errorText: _error),
            obscureText: true,
            autofocus: true,
            onSubmitted: (_) => _import(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(onPressed: _busy ? null : _import, child: Text(context.l10n.import)),
      ],
    );
  }
}
