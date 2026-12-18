// The desktop's window and tray: the custom title bar hides the native one, closing the window keeps the app in
// the system tray, and the tray menu shows it again or quits.
import 'dart:async';
import 'dart:io';

import 'package:window_manager/window_manager.dart' as wm;
import 'package:tray_manager/tray_manager.dart';

class DesktopLifecycle {
  DesktopLifecycle._();

  static wm.Window? _window;
  static TrayIcon? _tray;
  static final List<Object> _keepAlive = [];
  static bool _quitting = false;
  static bool _trayReady = false;

  /// Hides the native title bar (except on macOS) and makes closing the window hide it instead of quitting.
  static Future<void> startWindow() async {
    try {
      final window = _currentWindow();
      _window = window;
      if (window == null) return;
      if (!Platform.isMacOS) {
        window.titleBarStyle = wm.TitleBarStyle.hidden;
        window.isWindowControlButtonsVisible = false;
      }
      _keepAlive.add(window.addListener((event) {
        // Without a usable tray, closing must still close the app instead of hiding it forever.
        if (event is wm.WindowCloseRequestedEvent && !_quitting && _trayReady) {
          event.request.cancel();
          window.hide();
        }
      }));
    } catch (_) {}
  }

  /// Adds the system tray icon with the show/quit menu.
  static Future<void> startTray({required String appName, required String showLabel, required String quitLabel}) async {
    if (!(Platform.isLinux || Platform.isWindows || Platform.isMacOS)) return;
    try {
      final icon = TrayIcon.create();
      if (icon == null) return;
      _tray = icon;
      final image = ImageAsset.fromAsset('assets/brand/icon.png');
      if (image != null) {
        _keepAlive.add(image);
        icon.icon = image;
      }
      icon.setTooltip(appName);

      final menu = Menu.create();
      if (menu != null) {
        _keepAlive.add(menu);
        final showItem = MenuItem.createWithLabelAndType(showLabel, MenuItemType.normal);
        if (showItem != null) {
          _keepAlive.add(showItem);
          showItem.addListener((event) {
            if (event is MenuItemClickedEvent) show();
          });
          menu.addItem(showItem);
        }
        menu.addSeparator();
        final quitItem = MenuItem.createWithLabelAndType(quitLabel, MenuItemType.normal);
        if (quitItem != null) {
          _keepAlive.add(quitItem);
          quitItem.addListener((event) {
            if (event is MenuItemClickedEvent) quit();
          });
          menu.addItem(quitItem);
        }
        icon.setContextMenu(menu);
        // Linux panels show the exported menu themselves; elsewhere the right button opens it.
        icon.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      }

      _keepAlive.add(icon.addListener((event) {
        if (event is TrayIconClickedEvent || event is TrayIconDoubleClickedEvent) show();
      }));
      _trayReady = icon.setVisible(true);
    } catch (_) {}
  }

  /// Brings the hidden window back (tray click or menu).
  static void show() {
    try {
      final window = _window ?? _currentWindow();
      if (window == null) return;
      window.show();
      window.focus();
    } catch (_) {}
  }

  /// Really quits: the next close request is not hidden in the tray.
  static void quit() {
    _quitting = true;
    try {
      _tray?.setVisible(false);
    } catch (_) {}
    final window = _window ?? _currentWindow();
    try {
      if (window == null || !window.close()) exit(0);
    } catch (_) {
      exit(0);
    }
    // In case the window manager ignores the close request while hidden.
    Timer(const Duration(milliseconds: 500), () => exit(0));
  }

  static wm.Window? _currentWindow() {
    try {
      return wm.WindowManager.instance.getCurrent();
    } catch (_) {
      return null;
    }
  }
}
