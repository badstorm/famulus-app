import 'dart:convert';

import 'package:famulus_app/api/sse.dart';
import 'package:famulus_app/app.dart';
import 'package:famulus_app/state/app_state.dart';
import 'package:famulus_app/state/notifier.dart';
import 'package:famulus_app/state/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

class _RecordingNotifier implements Notifier {
  final shown = <(String, String, String)>[];
  void Function(String payload)? open;

  @override
  Future<void> init(void Function(String payload) onOpen) async => open = onOpen;

  @override
  Future<void> show(int id, String title, String body, String payload) async => shown.add((title, body, payload));
}

void main() {
  late FakeAgent anubi;
  late AppState app;
  late _RecordingNotifier notifier;

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    anubi = FakeAgent(
      id: 'KEY-A',
      name: 'Anubi',
      runs: [makeRun(5, 'Check the invoices', origin: 'api')],
      notifications: [
        makeNotification(2, 'Downloading episode 1/2', source: 'downloader'),
        makeNotification(1, 'Order 42 imported', source: 'agent', runId: 5, read: true),
      ],
    );
    notifier = _RecordingNotifier();
    app = AppState(
      storage: MemoryStorage(),
      secrets: MemorySecrets(),
      connector: FakeConnector([anubi]),
      deviceName: 'test',
      notifier: notifier,
    );
    await tester.runAsync(() async {
      await app.load();
      await app.addAgent('anubi.test', anubi.password);
    });
    await tester.pumpWidget(FamulusApp(state: app));
    await tester.pumpAndSettle();
    addTearDown(app.dispose);
  }

  testWidgets('the bell and the list show the unread updates, live too; mark all read', (tester) async {
    await start(tester);
    expect(find.byKey(const Key('notifications-bell')), findsOneWidget);
    expect(app.current!.unread, 1);

    anubi.events.add(ServerEvent('notification', jsonEncode({
      'notification': {'id': 3, 'text': 'Halfway through the report', 'source': 'agent', 'createdAt': DateTime.now().toUtc().toIso8601String(), 'readAt': null},
    })));
    await tester.pumpAndSettle();
    expect(app.current!.notifications.first.text, 'Halfway through the report');
    expect(app.current!.unread, 2);

    await tester.tap(find.byKey(const Key('notifications-bell')));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.home, reason: 'the bell opens the dropdown, not the page');
    expect(find.text('Halfway through the report'), findsOneWidget);
    expect(find.text('Downloading episode 1/2'), findsOneWidget);
    expect(find.text('Order 42 imported'), findsOneWidget);

    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    expect(app.current!.unread, 0);
    expect(anubi.notifications.every((n) => !n.unread), isTrue);
    expect(find.text('Mark all read'), findsNothing);

    await tester.tap(find.text('See all notifications'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.notifications);
    expect(find.text('Halfway through the report'), findsOneWidget);
    expect(find.text('Agent'), findsWidgets);
    expect(find.text('Downloader'), findsOneWidget);
  });

  testWidgets('tapping a notification in the dropdown opens the notifications page', (tester) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('notifications-bell')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Downloading episode 1/2'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.notifications);
    expect(app.current!.unread, 1, reason: 'opening the page does not mark it read');

    await tester.tap(find.text('Downloading episode 1/2'));
    await tester.pumpAndSettle();
    expect(anubi.notifications.firstWhere((n) => n.id == 2).unread, isFalse);
    expect(app.current!.unread, 0);
    await tester.tap(find.text('Order 42 imported'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.run);
    expect(app.runId, 5);
  });

  testWidgets('in the background a notification is shown; its click opens the run or the list', (tester) async {
    await start(tester);
    app.focused = false;
    anubi.events.add(ServerEvent('notification', jsonEncode({
      'notification': {'id': 4, 'text': 'Order 42 imported', 'source': 'odoo', 'createdAt': DateTime.now().toUtc().toIso8601String(), 'readAt': null},
    })));
    anubi.events.add(ServerEvent('notification', jsonEncode({
      'notification': {'id': 5, 'text': 'Working on run 5', 'source': 'agent', 'runId': 5, 'createdAt': DateTime.now().toUtc().toIso8601String(), 'readAt': null},
    })));
    await tester.pump(const Duration(seconds: 1));
    expect(notifier.shown, [
      ('Anubi', 'Order 42 imported', 'KEY-A:0'),
      ('Anubi', 'Working on run 5', 'KEY-A:5'),
    ]);
    notifier.open!('KEY-A:0');
    await tester.pumpAndSettle();
    expect(app.page, AppPage.notifications);
    notifier.open!('KEY-A:5');
    await tester.pumpAndSettle();
    expect(app.page, AppPage.run);
    expect(app.runId, 5);
  });
}
