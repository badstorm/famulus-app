import 'dart:convert';

import 'package:famulus_app/app.dart';
import 'package:famulus_app/api/sse.dart';
import 'package:famulus_app/state/app_state.dart';
import 'package:famulus_app/state/notifier.dart';
import 'package:famulus_app/state/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

class RecordingNotifier implements Notifier {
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
  late RecordingNotifier notifier;

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    anubi = FakeAgent(id: 'KEY-A', name: 'Anubi', runs: [makeRun(2, 'What is 17 times 23?', origin: 'chat')]);
    notifier = RecordingNotifier();
    app = AppState(storage: MemoryStorage(), secrets: MemorySecrets(), connector: FakeConnector([anubi]), deviceName: 'test', notifier: notifier);
    await tester.runAsync(() async {
      await app.load();
      await app.addAgent('anubi.test', anubi.password);
    });
    await tester.pumpWidget(FamulusApp(state: app));
    await tester.pumpAndSettle();
    addTearDown(app.dispose);
  }

  testWidgets('general settings hold only language, theme, password and devices; notifications are on their page', (tester) async {
    await start(tester);
    app.go(AppPage.settings);
    await tester.pumpAndSettle();
    expect(find.text('General'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('OWNER PASSWORD'), findsOneWidget);
    expect(find.text('DEVICES'), findsOneWidget);
    expect(find.text('Connected famuli'), findsNothing);
    expect(find.byKey(const Key('notifications')), findsOneWidget);
    await tester.tap(find.byKey(const Key('notifications')));
    await tester.pumpAndSettle();
    expect(app.settings.notifications, isFalse);

    app.go(AppPage.notifications);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('notifications')), findsNothing);
  });

  testWidgets('modules page has a General tab and a tab for each external module; the core module database stays out', (tester) async {
    await start(tester);
    app.go(AppPage.modules);
    await tester.pumpAndSettle();
    expect(find.text('General'), findsOneWidget);
    expect(find.text('imap'), findsOneWidget);
    expect(find.text('chat'), findsOneWidget);
    expect(find.text('database'), findsNothing);
    expect(find.text('Workspaces folder'), findsOneWidget);
    expect(find.text('Identity'), findsOneWidget);
    expect(find.text('Runs'), findsOneWidget);
    expect(find.text('Model'), findsOneWidget);
    expect(find.text('Agent harness'), findsOneWidget);
    expect(find.text('pi'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.widgetWithText(TextField, 'pi'), findsNothing);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('pi').last);
    await tester.pumpAndSettle();
    expect(find.text('pi'), findsOneWidget);
    expect(find.text('Provider id'), findsNothing);
    expect(find.text('Model reference'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'https://models.example/v1'), 'https://other.example/v1');
    await tester.tap(find.byKey(const ValueKey('save-section-ai')));
    await tester.pumpAndSettle();
    expect(anubi.saved['ai'], containsPair('openai_base_url', 'https://other.example/v1'));
    expect(anubi.saved['ai'], containsPair('openai_provider_id', 'openai'));
    expect(anubi.saved['ai'], containsPair('model_name', 'openai/qwen'));

    await tester.tap(find.text('imap'));
    await tester.pumpAndSettle();
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('IMAP host'), findsOneWidget);

    await tester.tap(find.text('chat'));
    await tester.pumpAndSettle();
    expect(find.text('Talks with the owner'), findsOneWidget);
    expect(find.textContaining('no channel'), findsOneWidget);
    expect(find.text('This module has no configuration.'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Send a test message'), findsOneWidget);
  });

  testWidgets('core config sections are edited in the General tab', (tester) async {
    await start(tester);
    app.go(AppPage.modules);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '/data/workspaces'), '/srv/workspaces');
    await tester.tap(find.byKey(const ValueKey('save-section-workspaces_dir')));
    await tester.pumpAndSettle();
    expect(anubi.saved['workspaces_dir'], '/srv/workspaces');
    expect(find.text('Saved changes apply after a restart of Anubi.'), findsOneWidget);
  });

  testWidgets('a module section is edited in its form and saved whole; a secret left alone stays masked', (tester) async {
    await start(tester);
    app.go(AppPage.modules);
    await tester.pumpAndSettle();
    await tester.tap(find.text('imap'));
    await tester.pumpAndSettle();
    expect(find.text('IMAP host'), findsOneWidget);
    expect(find.byTooltip('The IMAP server address'), findsOneWidget);
    expect(find.text('host'), findsNothing);
    expect(find.text('The IMAP server address'), findsNothing);
    expect(find.text('Saved on the agent: type to replace it'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'imap.example.com'), 'mail.badstorm.xyz');
    await tester.enterText(find.widgetWithText(TextField, 'Default: 993'), '143');
    await tester.enterText(find.widgetWithText(TextField, 'noreply@example.com'), 'noreply@example.com\nbot@example.com\n');
    await tester.tap(find.byType(Switch).last);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(anubi.saved['mail'], {
      'host': 'mail.badstorm.xyz',
      'user': 'developer@badstorm.xyz',
      'password': '***',
      'ignore_senders': ['noreply@example.com', 'bot@example.com'],
      'port': 143,
      'tls': false,
    });
    expect(find.text('Saved changes apply after a restart of Anubi.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Restart'));
    await tester.pumpAndSettle();
    expect(anubi.restarts, 1);
    expect(find.text('Saved changes apply after a restart of Anubi.'), findsNothing);
  });

  testWidgets('an action with input asks for it, then shows the result', (tester) async {
    await start(tester);
    app.go(AppPage.modules);
    await tester.pumpAndSettle();
    await tester.tap(find.text('chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Send a test message'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'hello');
    await tester.tap(find.widgetWithText(FilledButton, 'Run'));
    await tester.pumpAndSettle();
    expect((anubi.actions.single.$1, anubi.actions.single.$2), ('chat', 'test'));
    expect(anubi.actions.single.$3, {'text': 'hello'});
    expect(find.textContaining('"messages": 12'), findsOneWidget);
  });

  testWidgets('in the background, a question is notified and its click opens the run', (tester) async {
    await start(tester);
    final request = {
      'id': 5,
      'kind': 'question',
      'status': 'open',
      'message': 'Which invoice?',
      'questions': [{'id': 'q', 'question': 'Which invoice?', 'options': []}],
      'run': {'id': 2, 'origin': 'chat'},
    };
    anubi.events.add(ServerEvent('run.request', '{"request": ${_json(request)}}'));
    await tester.pumpAndSettle();
    expect(notifier.shown, isEmpty, reason: 'the app is in front');
    app.focused = false;
    anubi.events.add(ServerEvent('run.request', '{"request": ${_json(request)}}'));
    // A run another device asked for ends quietly; one this app asked for is notified.
    anubi.events.add(ServerEvent('run.finished', '{"run": ${_json(_run(2, 'device:99'))}}'));
    anubi.events.add(ServerEvent('run.finished', '{"run": ${_json(_run(2, 'device:1'))}}'));
    await tester.pump(const Duration(seconds: 1));
    expect(notifier.shown, [
      ('Anubi', 'Which invoice?', 'KEY-A:2'),
      ('Anubi', 'What is 17 times 23? · done', 'KEY-A:2'),
    ]);
    notifier.open!('KEY-A:2');
    await tester.pumpAndSettle();
    expect(app.page, AppPage.run);
    expect(app.runId, 2);
    await app.setSettings(app.settings.copyWith(notifications: false));
    anubi.events.add(ServerEvent('run.request', '{"request": ${_json(request)}}'));
    await tester.pump(const Duration(seconds: 1));
    expect(notifier.shown, hasLength(2));
  });
}

Map<String, dynamic> _run(int id, String requester) => {
      'id': id,
      'status': 'done',
      'origin': 'api',
      'title': 'What is 17 times 23?',
      'prompt': 'p',
      'answer': '391',
      'requester': requester,
      'createdAt': '2026-12-18T13:13:00.000Z',
    };

String _json(Object v) => jsonEncode(v);
