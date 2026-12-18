// Desktop window and tray: the custom title bar hides the native one on Linux/Windows, closing the window keeps
// the app in the system tray, and the tray menu shows it again or quits.
import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart' as wm;

import '../brand/theme.dart';
import '../ui/common.dart';
import 'window_service.dart';

class DesktopWindowService implements WindowService {
  static wm.Window? _window;
  static TrayIcon? _tray;
  static final List<Object> _keepAlive = [];
  static bool _quitting = false;
  static bool _trayReady = false;
  static Rect? _hiddenBounds;
  static bool _hiddenMaximized = false;

  @override
  bool get customTitleBar => Platform.isLinux || Platform.isWindows;

  @override
  Future<void> start() async {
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
          _hideWindow(window);
        }
      }));
    } catch (_) {}
  }

  static void _hideWindow(wm.Window window) {
    final bounds = window.bounds;
    if (bounds.width > 0 && bounds.height > 0) _hiddenBounds = Rect.fromLTWH(bounds.x, bounds.y, bounds.width, bounds.height);
    _hiddenMaximized = window.isMaximized;
    window.hide();
  }

  @override
  Future<void> startTray({required String appName, required String showLabel, required String quitLabel}) async {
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

  @override
  void show() {
    try {
      final window = _window ?? _currentWindow();
      if (window == null) return;
      final wasVisible = window.isVisible;
      window.show();
      window.focus();
      // Flutter 3.50 on Wayland does not recreate its subsurface when a hidden window comes back at the same size
      // (flutter#197519): force a size change once so the view is allocated again.
      if (!wasVisible && _isWayland) {
        final bounds = _hiddenBounds;
        final maximized = _hiddenMaximized || window.isMaximized;
        _hiddenBounds = null;
        _hiddenMaximized = false;
        Timer(const Duration(milliseconds: 60), () {
          try {
            if (maximized) {
              window.unmaximize();
              Timer(const Duration(milliseconds: 60), () {
                try {
                  window.maximize();
                  window.focus();
                } catch (_) {}
              });
            } else if (bounds != null) {
              window.bounds = Rect.fromLTWH(bounds.left, bounds.top, bounds.width + 1, bounds.height).toNative();
              Timer(const Duration(milliseconds: 60), () {
                try {
                  window.bounds = bounds.toNative();
                  window.focus();
                } catch (_) {}
              });
            } else {
              final current = window.bounds;
              if (current.width > 0 && current.height > 0) {
                window.bounds = Rect.fromLTWH(current.x, current.y, current.width + 1, current.height).toNative();
                Timer(const Duration(milliseconds: 60), () {
                  try {
                    window.bounds = Rect.fromLTWH(current.x, current.y, current.width, current.height).toNative();
                    window.focus();
                  } catch (_) {}
                });
              }
            }
          } catch (_) {}
        });
      }
    } catch (_) {}
  }

  static bool get _isWayland =>
      Platform.isLinux &&
      (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty &&
      Platform.environment['GDK_BACKEND'] != 'x11';

  @override
  void quit() {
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

  @override
  Widget wrapShell(Widget child) => customTitleBar ? wm.DragToResizeArea(child: child) : child;

  @override
  Widget wrapTopBar(Widget bar) => customTitleBar
      ? Stack(
          children: [
            Positioned.fill(child: wm.DragToMoveArea(child: const SizedBox.expand())),
            bar,
          ],
        )
      : bar;

  @override
  List<Widget> topBarControls() => customTitleBar ? const [_WindowControls()] : const [];

  static wm.Window? _currentWindow() {
    try {
      return wm.WindowManager.instance.getCurrent();
    } catch (_) {
      return null;
    }
  }
}

class _WindowControls extends StatefulWidget {
  const _WindowControls();

  @override
  State<_WindowControls> createState() => _WindowControlsState();
}

class _WindowControlsState extends State<_WindowControls> {
  wm.Window? _window;
  wm.ListenerId? _listener;
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    try {
      final window = wm.WindowManager.instance.getCurrent();
      _window = window;
      if (window != null) {
        _maximized = window.isMaximized;
        _listener = window.addListener(_onWindowEvent);
      }
    } catch (_) {}
  }

  void _onWindowEvent(wm.WindowEvent event) {
    if (event is wm.WindowMaximizedEvent || event is wm.WindowRestoredEvent) {
      if (mounted) setState(() => _maximized = _window?.isMaximized ?? false);
    }
  }

  @override
  void dispose() {
    final window = _window;
    final listener = _listener;
    if (window != null && listener != null) {
      try {
        window.removeListener(listener);
      } catch (_) {}
    }
    super.dispose();
  }

  wm.Window? _target() {
    try {
      return _window ?? wm.WindowManager.instance.getCurrent();
    } catch (_) {
      return null;
    }
  }

  void _act(void Function(wm.Window window) action) {
    final window = _target();
    if (window == null) return;
    try {
      action(window);
    } catch (_) {}
  }

  void _toggleMaximize() {
    final window = _target();
    if (window == null) return;
    try {
      if (window.isMaximized) {
        window.unmaximize();
      } else {
        window.maximize();
      }
      if (mounted) setState(() => _maximized = window.isMaximized);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowButton(
          key: const Key('window-minimize'),
          tooltip: l.windowMinimize,
          icon: Icons.remove,
          onTap: () => _act((w) => w.minimize()),
        ),
        _WindowButton(
          key: const Key('window-maximize'),
          tooltip: _maximized ? l.windowRestore : l.windowMaximize,
          icon: _maximized ? Icons.filter_none : Icons.crop_square,
          iconSize: 15,
          onTap: _toggleMaximize,
        ),
        _WindowButton(
          key: const Key('window-close'),
          tooltip: l.windowClose,
          icon: Icons.close,
          onTap: () => _act((w) => w.close()),
        ),
      ],
    );
  }
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({super.key, required this.tooltip, required this.icon, required this.onTap, this.iconSize = 16});

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: _hover ? t.panel2 : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(widget.icon, size: widget.iconSize, color: _hover ? t.text : t.muted),
          ),
        ),
      ),
    );
  }
}
