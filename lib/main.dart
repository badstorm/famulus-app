import 'package:flutter/widgets.dart';

import 'api/client.dart';
import 'app.dart';
import 'state/app_state.dart';
import 'state/storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(storage: await FileStorage.standard(), secrets: const SecureSecrets(), connector: HttpConnector());
  runApp(FamulusApp(state: state));
  await state.load();
}
