import 'package:famulus_app/api/models.dart';
import 'package:famulus_app/app.dart';
import 'package:famulus_app/state/app_state.dart';
import 'package:famulus_app/state/storage.dart';
import 'package:famulus_app/ui/compose.dart';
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
    await tester.tap(find.byKey(const Key('settings-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generali'));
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
    await tester.enterText(find.descendant(of: find.byType(ComposeBox), matching: find.byType(TextField)), 'Check the unanswered emails');
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(anubi.tasks, ['Check the unanswered emails']);
    expect(find.text('CAME IN'), findsOneWidget);
    expect(find.text('Check the unanswered emails'), findsWidgets);
  });

  testWidgets('a finished run takes a follow-up, which opens the run that continues it', (tester) async {
    await start(tester);
    app.openRun(2);
    await tester.pumpAndSettle();
    expect(find.text('FOLLOW UP'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byType(ComposeBox), matching: find.byType(TextField)), 'Now times 24');
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(anubi.followUps, [(2, 'Now times 24')]);
    expect(app.runId, isNot(2));
    expect(find.text('Continues run 2'), findsOneWidget);
  });

  testWidgets('a running run can be stopped and takes no follow-up yet', (tester) async {
    await start(tester);
    app.openRun(3);
    await tester.pumpAndSettle();
    expect(find.text('You can follow up when the run has finished.'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Stop'));
    await tester.pumpAndSettle();
    expect(anubi.cancelled, [3]);
  });

  testWidgets('the files page lists the files the runs wrote and leaves logs out', (tester) async {
    await start(tester);
    final at = DateTime.now();
    anubi.files.add(RecentFile(
      file: WorkspaceFile(path: 'request-1/report.pdf', name: 'report.pdf', size: 2048, modifiedAt: at),
      runId: 2,
      runTitle: 'What is 17 times 23?',
      workspace: const Workspace(id: 3, key: 'chat', name: 'chat'),
    ));
    anubi.files.add(RecentFile(
      file: WorkspaceFile(path: 'download-1.log', name: 'download-1.log', size: 17, modifiedAt: at),
      runId: 2,
      runTitle: 'What is 17 times 23?',
      workspace: const Workspace(id: 3, key: 'chat', name: 'chat'),
    ));
    app.go(AppPage.files);
    await tester.pumpAndSettle();
    expect(find.text('report.pdf'), findsOneWidget);
    expect(find.text('download-1.log'), findsNothing);
    expect(find.textContaining('request-1 · run 2'), findsOneWidget);
    await tester.tap(find.text('report.pdf'));
    await tester.pumpAndSettle();
    expect(app.runId, 2);
  });

  testWidgets('a run page lists only the files worth showing, not logs', (tester) async {
    await start(tester);
    final at = DateTime.now();
    anubi.runs.insert(0, Run(
      id: 4,
      status: RunStatus.done,
      origin: 'api',
      title: 'Download the movie',
      prompt: 'Download the movie',
      answer: 'Done.',
      workspaceName: 'app:tasks',
      workspaceId: 3,
      createdAt: at,
      written: [
        WorkspaceFile(path: 'report.pdf', name: 'report.pdf', size: 2048, modifiedAt: at),
        WorkspaceFile(path: 'download-1.log', name: 'download-1.log', size: 17, modifiedAt: at),
      ],
    ));
    await app.current!.refresh();
    app.openRun(4);
    await tester.pumpAndSettle();
    expect(find.text('report.pdf'), findsOneWidget);
    expect(find.text('download-1.log'), findsNothing);
  });

  testWidgets('a workspace opens on its folders', (tester) async {
    await start(tester);
    anubi.folders[''] = const [
      WorkspaceFile(path: 'notes', name: 'notes', size: 0, dir: true),
      WorkspaceFile(path: 'NOTES.md', name: 'NOTES.md', size: 10),
      WorkspaceFile(path: 'download-1.log', name: 'download-1.log', size: 17),
    ];
    anubi.folders['notes'] = const [WorkspaceFile(path: 'notes/today.md', name: 'today.md', size: 5)];
    app.go(AppPage.workspaces);
    await tester.pumpAndSettle();
    await tester.tap(find.text('badstorm-developer'));
    await tester.pumpAndSettle();
    expect(find.text('NOTES.md'), findsOneWidget);
    expect(find.text('download-1.log'), findsNothing);
    await tester.tap(find.text('notes'));
    await tester.pumpAndSettle();
    expect(find.text('today.md'), findsOneWidget);
    await tester.tap(find.text('Workspaces').last);
    await tester.pumpAndSettle();
    expect(find.text('today.md'), findsNothing);
  });

  testWidgets('the search in the top bar shows the matching runs', (tester) async {
    await start(tester);
    await tester.enterText(find.byType(TextField).first, '17 times');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(app.page, AppPage.activity);
    expect(find.text('What is 17 times 23?'), findsOneWidget);
    expect(find.text('Summary of the week'), findsNothing);
  });

  testWidgets('the famulus menu removes a famulus with the trash button', (tester) async {
    await start(tester);
    expect(app.sessions, hasLength(2));
    await tester.tap(find.byTooltip('Your famuli'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('remove-famulus-KEY-M')));
    await tester.pumpAndSettle();
    expect(app.sessions.map((s) => s.agent.id), ['KEY-A']);
    expect(app.current!.agent.name, 'Anubi');
    await tester.tap(find.byTooltip('Your famuli'));
    await tester.pumpAndSettle();
    expect(find.text('Minerva'), findsNothing);
  });


  testWidgets('the top bar has the custom window controls', (tester) async {
    await start(tester);
    expect(find.byKey(const Key('window-minimize')), findsOneWidget);
    expect(find.byKey(const Key('window-maximize')), findsOneWidget);
    expect(find.byKey(const Key('window-close')), findsOneWidget);
    expect(find.byTooltip('Minimize'), findsOneWidget);
    expect(find.byTooltip('Maximize'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
  });

  testWidgets('recent files on the home leave logs out', (tester) async {
    await start(tester);
    final at = DateTime.now();
    anubi.files.addAll([
      RecentFile(
        file: WorkspaceFile(path: 'report.pdf', name: 'report.pdf', size: 2048, modifiedAt: at),
        runId: 2,
        runTitle: 'What is 17 times 23?',
        workspace: const Workspace(id: 3, key: 'chat', name: 'chat'),
      ),
      RecentFile(
        file: WorkspaceFile(path: 'download-1.log', name: 'download-1.log', size: 17, modifiedAt: at),
        runId: 2,
        runTitle: 'What is 17 times 23?',
        workspace: const Workspace(id: 3, key: 'chat', name: 'chat'),
      ),
    ]);
    await app.current!.refresh();
    await tester.pumpAndSettle();
    expect(find.text('report.pdf'), findsOneWidget);
    expect(find.text('download-1.log'), findsNothing);
  });

  testWidgets('a Markdown answer is rendered, not shown as raw markers', (tester) async {
    await start(tester);
    anubi.runs.insert(0, makeRun(4, 'Markdown answer', answer: '**Cosa ho fatto**\n\n1. Ricerca\n2. Download\n\n```\n/srv/storage/film.mp4\n```'));
    await app.current!.refresh();
    app.openRun(4);
    await tester.pumpAndSettle();
    expect(find.textContaining('**Cosa ho fatto**', findRichText: true), findsNothing);
    expect(find.textContaining('Cosa ho fatto', findRichText: true), findsWidgets);
    expect(find.textContaining('Ricerca', findRichText: true), findsWidgets);
    expect(find.textContaining('/srv/storage/film.mp4', findRichText: true), findsWidgets);
  });

}
