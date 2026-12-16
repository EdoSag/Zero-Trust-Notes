import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zero_trust_core/testing.dart';
import 'package:zero_trust_core/zero_trust_core.dart';
import 'package:zerotrust_notes/main.dart';
import 'package:zerotrust_notes/src/features/legacy_import/presentation/legacy_import.dart';

import 'support/notes_overrides.dart';

const email = 'edo@example.com';
const password = 'correct horse battery';

void main() {
  late ProviderContainer container;
  late FakeSyncBackend server;
  late FakeAccountBackendWithEvents backend;

  setUp(() {
    server = FakeSyncBackend();
    backend = FakeAccountBackendWithEvents();
    container = ProviderContainer(
      overrides: [
        ...notesTestOverrides(server: server, deviceId: 'test-device'),
        accountServiceProvider.overrideWith(
          (ref) => AccountService(
            backend,
            params: const KdfParams(iterations: 1000),
            legacyParams: const KdfParams(iterations: 1000),
          ),
        ),
        legacySourcesProvider.overrideWithValue((userId) => const []),
      ],
    );
  });

  tearDown(() => container.dispose());

  /// Crypto and the database run on real timers; let them finish, and let
  /// page transitions finish too.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('sign up shows the recovery key before any notes, then lock and unlock', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ZeroTrustNotesApp()),
    );
    await settle(tester); // Strings load; the gate reads the device.
    expect(find.text('Zero-Trust Notes'), findsOneWidget);

    await tester.tap(find.text('Sign in or create an account'));
    await tester.pump();
    await tester.tap(find.text('Create a Zero-Trust account'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), password);
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), password);
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await settle(tester);

    // The vault stays locked until the user confirms they saved the key.
    expect(find.text('Save your recovery key'), findsOneWidget);
    expect(container.read(vaultControllerProvider), isA<VaultLocked>());

    await tester.tap(find.text('I saved my recovery key somewhere safe'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await settle(tester);
    expect(find.text('No notes yet. Tap + to create one.'), findsOneWidget);

    container.read(vaultControllerProvider.notifier).lock();
    await settle(tester);
    expect(find.text('Zero-Trust Notes is locked'), findsOneWidget);
    expect(find.text(email), findsOneWidget);

    await tester.enterText(find.byType(TextField), password);
    await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
    await settle(tester);
    expect(find.text('No notes yet. Tap + to create one.'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    // Notes' exports and imports are on the shared Backup page.
    await tester.scrollUntilVisible(find.text('Backup, import and export'), 200);
    await tester.tap(find.text('Backup, import and export'));
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Export all notes'), 200);
    expect(find.text('Export all notes'), findsOneWidget);

    // Locking cancels the auto-lock timer and pops back to the unlock screen.
    container.read(vaultControllerProvider.notifier).lock();
    await settle(tester);
    expect(find.text('Zero-Trust Notes is locked'), findsOneWidget);
  });

  testWidgets('backgrounding on the recovery-key screen asks for the password again', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ZeroTrustNotesApp()),
    );
    await settle(tester); // Strings load; the gate reads the device.
    await tester.tap(find.text('Sign in or create an account'));
    await tester.pump();
    await tester.tap(find.text('Create a Zero-Trust account'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), password);
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), password);
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await settle(tester);
    expect(find.text('Save your recovery key'), findsOneWidget);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(find.text('Save your recovery key'), findsNothing);
    expect(find.text('Zero-Trust Notes is locked'), findsOneWidget);
  });

  testWidgets('a short trip to the background keeps notes open; auto-lock follows the setting', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ZeroTrustNotesApp()),
    );
    await settle(tester); // Strings load; the gate reads the device.
    await tester.tap(find.text('Sign in or create an account'));
    await tester.pump();
    await tester.tap(find.text('Create a Zero-Trust account'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), password);
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), password);
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await settle(tester);
    await tester.tap(find.text('I saved my recovery key somewhere safe'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await settle(tester);
    expect(find.text('No notes yet. Tap + to create one.'), findsOneWidget);

    void background() {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    // The default is 5 minutes, so switching apps for a moment doesn't lock.
    background();
    await settle(tester);
    expect(container.read(vaultControllerProvider), isA<VaultUnlocked>());
    expect(find.text('No notes yet. Tap + to create one.'), findsOneWidget);

    await container.read(ztAutoLockProvider.notifier).set(Duration.zero);
    background();
    await settle(tester);
    expect(find.text('Zero-Trust Notes is locked'), findsOneWidget);
  });

  testWidgets('auto-lock with the editor open returns to the lock screen cleanly', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ZeroTrustNotesApp()),
    );
    await settle(tester); // Strings load; the gate reads the device.
    await tester.tap(find.text('Sign in or create an account'));
    await tester.pump();
    await tester.tap(find.text('Create a Zero-Trust account'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), password);
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), password);
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await settle(tester);
    await tester.tap(find.text('I saved my recovery key somewhere safe'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await settle(tester);
    await tester.runAsync(
      () => container.read(ztAutoLockProvider.notifier).set(const Duration(minutes: 1)),
    );

    await tester.tap(find.byTooltip('Create new note'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('note_title_field')), 'Half written');

    // Idle for the full minute with the editor open: it locks without errors.
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    await settle(tester);
    expect(container.read(vaultControllerProvider), isA<VaultLocked>());
    expect(find.byKey(const Key('note_title_field')), findsNothing);
    expect(find.text('Zero-Trust Notes is locked'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10)); // Riverpod's retry timer
  });

  testWidgets('use without an account: notes open and are saved with no sign-in and no server', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const ZeroTrustNotesApp()),
    );
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Use without an account'));
    await settle(tester);

    expect(find.text('No notes yet. Tap + to create one.'), findsOneWidget);
    expect(find.text('On this device only'), findsOneWidget);
    expect((container.read(vaultControllerProvider) as VaultUnlocked).local, isTrue);
    expect(backend.currentUserId, isNull);
    expect(backend.authPasswords, isEmpty);

    await tester.tap(find.byTooltip('Create new note'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('note_title_field')), 'Written offline');
    await tester.pageBack();
    await settle(tester);
    expect(find.text('Written offline'), findsOneWidget);
    expect(server.rows, isEmpty, reason: 'nothing leaves the device');
    expect(container.read(ztSyncControllerProvider).error, isNull);

    // Locking returns to the local unlock; with no screen lock and no
    // passcode it opens again by itself.
    container.read(vaultControllerProvider.notifier).lock();
    await settle(tester);
    expect((container.read(vaultControllerProvider) as VaultUnlocked).local, isTrue);

    // Settings show the local rows, not the account's.
    await tester.tap(find.byTooltip('Open navigation menu'));
    await settle(tester);
    await tester.tap(find.text('Settings'));
    await settle(tester);
    expect(find.text('Sign in to back up and sync'), findsOneWidget);
    expect(find.text('Sign out'), findsNothing);

    // Nothing locks this vault by itself (no screen lock, no passcode), so
    // stop the idle timer before the test ends.
    await tester.runAsync(() => container.read(ztAutoLockProvider.notifier).set(null));
    await tester.pump(const Duration(seconds: 10));
  });
}
