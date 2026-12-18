// The system's notifications: what an agent asks of the owner, and the end of the work they gave it, while the app
// is not the window in front.
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Shows a notification; a click on it gives its payload back.
abstract class Notifier {
  Future<void> init(void Function(String payload) onOpen);
  Future<void> show(int id, String title, String body, String payload);
}

/// No notifications: in tests, and where the system has none.
class SilentNotifier implements Notifier {
  @override
  Future<void> init(void Function(String payload) onOpen) async {}

  @override
  Future<void> show(int id, String title, String body, String payload) async {}
}

class SystemNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  @override
  Future<void> init(void Function(String payload) onOpen) async {
    if (!(Platform.isLinux || Platform.isMacOS || Platform.isWindows)) return;
    try {
      _ready = await _plugin.initialize(
            settings: const InitializationSettings(
              linux: LinuxInitializationSettings(defaultActionName: 'Open'),
              macOS: DarwinInitializationSettings(),
              windows: WindowsInitializationSettings(
                appName: 'Famulus',
                appUserModelId: 'duckpage.Famulus',
                guid: '6b2f4c1e-3d8a-4f5b-9c7e-1a2b3c4d5e6f',
              ),
            ),
            onDidReceiveNotificationResponse: (r) {
              if (r.payload != null) onOpen(r.payload!);
            },
          ) ??
          false;
    } catch (_) {
      // No notification service (a minimal desktop, a sandbox without the portal): the app works without them.
      _ready = false;
    }
  }

  @override
  Future<void> show(int id, String title, String body, String payload) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: payload,
        notificationDetails: const NotificationDetails(
          linux: LinuxNotificationDetails(defaultActionName: 'Open'),
          macOS: DarwinNotificationDetails(),
          windows: WindowsNotificationDetails(),
        ),
      );
    } catch (_) {}
  }
}
