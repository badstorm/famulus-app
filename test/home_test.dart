import 'package:famulus_app/api/models.dart';
import 'package:famulus_app/app.dart';
import 'package:famulus_app/state/app_state.dart';
import 'package:famulus_app/state/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

void main() {
  late FakeAgent anubi;
  late FakeAgent minerva;
  late AppState app;

  Future<void> start(WidgetTester tester, {String language = 'en'}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    anubi = FakeAgent(id: 'KEY-A', name: 'Anubi', runs: [
      makeRun(3, 'Summary of the week', status: RunStatus.running, origin: 'chat'),
      makeRun(2, 'What is 17 times 23?', origin: 'chat', answer: '17 × 23 = 391.'),
      makeRun(1, 'Nome Bar', status: RunStatus.waitingOwner),
    ], requests: [
      approval(1, 1, 'Send the reply to BadStorm Developer: Nome Bar', detail: 'Ciao, bello challenging!'),
    ]);
    minerva = FakeAgent(id: 'KEY-M', name: 'Minerva', requests: [approval(9, 12, 'Send the reminder to ACME')]);
    final storage = MemoryStorage();
    await storage.write('settings', {'language': language});
    app = AppState(storage: storage, secrets: MemorySecrets(), connector: FakeConnector([anubi, minerva]), deviceName: 'test');
    await tester.runAsync(() async {
      await app.load();
      await app.addAgent('minerva.test', minerva.password);
      await app.addAgent('anubi.test', anubi.password);
    });
    await tester.pumpWidget(FamulusApp(state: app));
    await tester.pumpAndSettle();
    addTearDown(app.dispose);
  }

  testWidgets('the home shows what to decide, what runs and the recent runs', (tester) async {
    await start(tester);
    expect(find.text('Anubi'), findsWidgets);
    expect(find.text('TO DECIDE · 1'), findsOneWidget);
    expect(find.text('Send the reply to BadStorm Developer: Nome Bar'), findsOneWidget);
    expect(find.text('Summary of the week'), findsOneWidget);
    expect(find.text('What is 17 times 23?'), findsOneWidget);
    expect(find.text('1 to decide from another famulus'), findsOneWidget);
  });

  testWidgets('approving from the home answers the request with the note', (tester) async {
    await start(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Note (optional)'), 'fine');
    await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
    await tester.pumpAndSettle();
    expect(anubi.answers.single.$1, 1);
    final a = anubi.answers.single.$2!.single;
    expect(a.values, ['approve']);
    expect(a.text, 'fine');
    expect(find.text('Nothing to decide.'), findsOneWidget);
  });

  testWidgets('choosing another agent fills the app with it', (tester) async {
    await start(tester);
    await tester.tap(find.byTooltip('Your famuli'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minerva').last);
    await tester.pumpAndSettle();
    expect(find.text('Send the reminder to ACME'), findsOneWidget);
    expect(find.text('Summary of the week'), findsNothing);
    expect(find.text('1 to decide from another famulus'), findsOneWidget);
  });

  testWidgets('in Italian, and the language is a select in Settings', (tester) async {
    await start(tester, language: 'it');
    expect(find.text('DA DECIDERE · 1'), findsOneWidget);
    expect(find.text('Approva'), findsOneWidget);
    await tester.tap(find.text('Impostazioni'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(app.settings.language, 'en');
    expect(find.text('THIS APP'), findsOneWidget);
  });

  testWidgets('a new task starts a run and opens its page', (tester) async {
    await start(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, 'New task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What should Anubi do?'), 'Check the unanswered emails');
    await tester.tap(find.widgetWithText(OutlinedButton, 'Send'));
    await tester.pumpAndSettle();
    expect(anubi.tasks, ['Check the unanswered emails']);
    expect(find.text('CAME IN'), findsOneWidget);
    expect(find.text('Check the unanswered emails'), findsWidgets);
  });
}
