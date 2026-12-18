import 'package:flutter/widgets.dart';

import 'api/client.dart';
import 'app.dart';
import 'l10n/app_localizations.dart';
import 'platform/platform.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = await AppPlatform.current();
  await platform.window.start();
  final state = AppState(
    storage: platform.storage,
    secrets: platform.secrets,
    connector: HttpConnector(),
    notifier: platform.notifier,
    files: platform.files,
    window: platform.window,
  );
  // On a desktop the app is "resumed" while its window is in front.
  AppLifecycleListener(onStateChange: (s) => state.focused = s == AppLifecycleState.resumed);
  runApp(FamulusApp(state: state));
  await state.load();
  final language = state.settings.locale?.languageCode ?? WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  final l = await AppLocalizations.delegate.load(Locale(language == 'it' ? 'it' : 'en'));
  await platform.window.startTray(appName: 'Famulus', showLabel: l.trayShow, quitLabel: l.trayQuit);
}
