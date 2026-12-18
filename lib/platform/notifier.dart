// The system notifications per platform: a desktop notification service or Android/iOS local notifications.
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../state/notifier.dart';

class DesktopNotifier implements Notifier {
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

class MobileNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  @override
  Future<void> init(void Function(String payload) onOpen) async {
    try {
      _ready = await _plugin.initialize(
            settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              iOS: DarwinInitializationSettings(
                requestAlertPermission: true,
                requestBadgePermission: true,
                requestSoundPermission: true,
              ),
            ),
            onDidReceiveNotificationResponse: (r) {
              if (r.payload != null) onOpen(r.payload!);
            },
          ) ??
          false;
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    } catch (_) {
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
          android: AndroidNotificationDetails(
            'famulus',
            'Famulus',
            channelDescription: 'Questions, approvals and updates from your famuli',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (_) {}
  }
}
