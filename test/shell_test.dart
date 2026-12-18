import 'package:famulus_app/app.dart';
import 'package:famulus_app/platform/file_service.dart';
import 'package:famulus_app/platform/mobile_window.dart';
import 'package:famulus_app/platform/window_service.dart';
import 'package:famulus_app/platform/platform.dart';
import 'package:famulus_app/state/app_state.dart';
import 'package:famulus_app/state/storage.dart';
import 'package:famulus_app/ui/shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

void main() {
  late FakeAgent anubi;
  late AppState app;

  Future<void> start(WidgetTester tester, {required Size size, WindowService? window}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    anubi = FakeAgent(id: 'KEY-A', name: 'Anubi', runs: [makeRun(7, 'Older zebra report')]);
    app = AppState(
      storage: MemoryStorage(),
      secrets: MemorySecrets(),
      connector: FakeConnector([anubi]),
      deviceName: 'test',
      window: window,
    );
    await tester.runAsync(() async {
      await app.load();
      await app.addAgent('anubi.test', anubi.password);
    });
    await tester.pumpWidget(FamulusApp(state: app));
    await tester.pumpAndSettle();
    addTearDown(app.dispose);
  }

  testWidgets('a narrow window uses the mobile shell with a drawer and no desktop chrome', (tester) async {
    await start(tester, size: const Size(430, 900));
    expect(find.byType(MobileShell), findsOneWidget);
    expect(find.byType(DesktopShell), findsNothing);
    expect(find.byType(Sidebar), findsNothing);
    expect(find.byKey(const Key('window-minimize')), findsNothing);
    expect(find.byKey(const Key('window-close')), findsNothing);
    expect(find.byKey(const Key('notifications-bell')), findsOneWidget);
    expect(find.byKey(const Key('settings-menu')), findsOneWidget);

    await tester.tap(find.byKey(const Key('mobile-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Cloud consults'), findsOneWidget);
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.activity);
    expect(find.byType(Drawer), findsNothing);
  });

  testWidgets('mobile search opens the dialog and goes to the activity results', (tester) async {
    await start(tester, size: const Size(430, 900));
    await tester.tap(find.byKey(const Key('mobile-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'zebra');
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.activity);
    expect(app.query, 'zebra');
    expect(find.text('Older zebra report'), findsOneWidget);
  });

  testWidgets('a wide window uses the desktop shell; mobile window service has no custom chrome', (tester) async {
    await start(tester, size: const Size(1280, 800), window: const MobileWindowService());
    expect(find.byType(DesktopShell), findsOneWidget);
    expect(find.byType(Sidebar), findsOneWidget);
    expect(find.byKey(const Key('window-minimize')), findsNothing);
    expect(currentWindowService(), isNot(isA<MobileWindowService>()));
    expect(currentFileService(), isA<DesktopFileService>());
  });
}
