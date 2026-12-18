import 'package:flutter/widgets.dart';

import 'api/client.dart';
import 'app.dart';
import 'state/app_state.dart';
import 'state/notifier.dart';
import 'state/storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
}
