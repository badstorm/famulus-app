import 'package:flutter/widgets.dart';

import 'desktop.dart';
import 'l10n/app_localizations.dart';

import 'api/client.dart';
import 'app.dart';
import 'state/app_state.dart';
import 'state/notifier.dart';
import 'state/storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DesktopLifecycle.startWindow();
  final state = AppState(
    storage: await FileStorage.standard(),
    secrets: const SecureSecrets(),
    connector: HttpConnector(),
    notifier: SystemNotifier(),
  );
  // On a desktop the app is "resumed" while its window is in front.
  AppLifecycleListener(onStateChange: (s) => state.focused = s == AppLifecycleState.resumed);
  runApp(FamulusApp(state: state));
  await state.load();
  final language = state.settings.locale?.languageCode ?? WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  final l = await AppLocalizations.delegate.load(Locale(language == 'it' ? 'it' : 'en'));
  await DesktopLifecycle.startTray(appName: 'Famulus', showLabel: l.trayShow, quitLabel: l.trayQuit);
}
