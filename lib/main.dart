import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import 'api/client.dart';
import 'app.dart';
import 'state/app_state.dart';
import 'state/notifier.dart';
import 'state/storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _useCustomTitleBar();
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

// Linux and Windows draw their own title bar in the app's top bar; macOS keeps its own.
void _useCustomTitleBar() {
  if (Platform.isMacOS) return;
  try {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return;
    window.titleBarStyle = TitleBarStyle.hidden;
    window.isWindowControlButtonsVisible = false;
  } catch (_) {}
}
