// The services the app needs from its platform, chosen once at startup: desktop window/tray/dialogs or mobile
// no-op window, local notifications, share sheet and secure store.
import 'dart:io';

import '../state/notifier.dart';
import '../state/storage.dart';
import 'desktop_window.dart';
import 'file_service.dart';
import 'mobile_window.dart';
import 'notifier.dart';
import 'secrets.dart';
import 'window_service.dart';

bool get isDesktopPlatform => Platform.isLinux || Platform.isMacOS || Platform.isWindows;
bool get isMobilePlatform => Platform.isAndroid || Platform.isIOS;

WindowService currentWindowService() => isDesktopPlatform ? DesktopWindowService() : const MobileWindowService();
FileService currentFileService() => isDesktopPlatform ? const DesktopFileService() : const MobileFileService();

class AppPlatform {
  const AppPlatform({required this.window, required this.notifier, required this.files, required this.storage, required this.secrets});

  final WindowService window;
  final Notifier notifier;
  final FileService files;
  final AppStorage storage;
  final SecretStore secrets;

  static Future<AppPlatform> current() async {
    final desktop = isDesktopPlatform;
    return AppPlatform(
      window: currentWindowService(),
      notifier: desktop ? DesktopNotifier() : MobileNotifier(),
      files: currentFileService(),
      storage: await FileStorage.standard(),
      secrets: desktop ? const DesktopSecrets() : const MobileSecrets(),
    );
  }
}
