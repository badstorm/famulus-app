// Mobile has no custom title bar and no system tray: the window is the platform's own.
import 'package:flutter/widgets.dart';

import 'window_service.dart';

class MobileWindowService implements WindowService {
  const MobileWindowService();

  @override
  bool get customTitleBar => false;

  @override
  Future<void> start() async {}

  @override
  Future<void> startTray({required String appName, required String showLabel, required String quitLabel}) async {}

  @override
  Widget wrapShell(Widget child) => child;

  @override
  Widget wrapTopBar(Widget bar) => bar;

  @override
  List<Widget> topBarControls() => const [];

  @override
  void show() {}

  @override
  void quit() {}
}
