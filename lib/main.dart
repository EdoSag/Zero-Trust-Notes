import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:zero_trust_core/zero_trust_core.dart';

import 'l10n/l10n.dart';
import 'src/app/app_gate.dart';
import 'src/features/sharing/shared_notebooks.dart';
import 'src/features/widgets/application/home_widget_sync_service.dart';
import 'src/features/widgets/presentation/widget_text_sync.dart';

const notesAppConfig = ZtAppConfig(
  appId: 'notes',
  displayName: 'Zero-Trust Notes',
);

Future<void> main() => ztRunApp(
  config: notesAppConfig,
  beforeStart: () => dotenv.load(fileName: '.env'),
  server: () => ZtServer.fromEnv(dotenv.env),
  prepare: () async {
    // The vault always cold-starts locked, but if the OS killed the previous
    // process before AppGate could clear them (a task kill rather than a
    // clean background pause), home-screen widget previews cached
    // mid-session would otherwise survive until the next lock. Unless the
    // user chose "Show details on the home screen", "locked" is the only
    // state a widget can show right after a cold start.
    await const HomeWidgetSyncService().clearUnlessAllowed();
    return const [];
  },
  overrides: [ztSpacePolicyProvider.overrideWithValue(notesSpacePolicy)],
  app: const ZeroTrustNotesApp(),
);

class ZeroTrustNotesApp extends StatelessWidget {
  const ZeroTrustNotesApp({super.key});

  @override
  Widget build(BuildContext context) {
    // The suite's theme with Notes' accent, light/dark choice and
    // wallpaper colours, like the other Zero-Trust apps.
    return ZtAppFrame(
      // On-device task switcher label; store name stays Zero-Trust Notes.
      title: 'ZT Notes',
      localizationsDelegates: const [AppL10n.delegate],
      home: const AppGate(),
      builder: (context, child) =>
          WidgetTextSync(child: child ?? const SizedBox.shrink()),
    );
  }
}
