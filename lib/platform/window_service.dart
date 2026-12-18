// What the app needs from the window and system tray; desktop and mobile provide their own implementation.
import 'package:flutter/widgets.dart';

abstract class WindowService {
  /// Whether the app draws its own title bar and window controls.
  bool get customTitleBar;

  /// Hides the native title bar and sets up the close-to-tray behavior where the platform has one.
  Future<void> start();

  /// Adds the system tray icon with its menu (no-op where there is no tray).
  Future<void> startTray({required String appName, required String showLabel, required String quitLabel});

  /// Wraps the app shell with the platform's resize/edge handling (if any).
  Widget wrapShell(Widget child);

  /// Wraps the top bar with the window drag area (if any).
  Widget wrapTopBar(Widget bar);

  /// The window controls to put at the end of the top bar (none on mobile).
  List<Widget> topBarControls();

  void show();
  void quit();
}
