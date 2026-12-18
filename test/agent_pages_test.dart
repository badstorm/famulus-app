import 'package:famulus_app/app.dart';
import 'package:famulus_app/state/app_state.dart';
import 'package:famulus_app/state/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

void main() {
  late FakeAgent anubi;
  late AppState app;

  Future<void> start(WidgetTester tester, {void Function(FakeAgent)? seed}) async {
    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    anubi = FakeAgent(id: 'KEY-A', name: 'Anubi');
    seed?.call(anubi);
    app = AppState(
      storage: MemoryStorage(),
      secrets: MemorySecrets(),
      connector: FakeConnector([anubi]),
      deviceName: 'test',
    );
    await tester.runAsync(() async {
      await app.load();
      await app.addAgent('anubi.test', anubi.password);
    });
    await tester.pumpWidget(FamulusApp(state: app));
    await tester.pumpAndSettle();
    addTearDown(app.dispose);
  }

  testWidgets('settings list device tokens, revoke another one, and change the owner password', (tester) async {
    await start(tester, seed: (a) {
      a.tokens.addAll([makeToken(1, 'this computer'), makeToken(2, 'phone')]);
    });
    app.go(AppPage.settings);
    await tester.pumpAndSettle();
    final scroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('phone'), 300, scrollable: scroll);
    expect(find.text('this computer · this device'), findsOneWidget);
    await tester.tap(find.text('Revoke'));
    await tester.pumpAndSettle();
    expect(anubi.revoked, [2]);
    expect(app.current!.agent.tokenId, 1);
    expect(anubi.tokens.map((t) => '${t.id}:${t.active}').toList(), ['1:true', '2:false']);
    expect(find.text('Revoke'), findsNothing);
    expect(find.textContaining('revoked'), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const Key('change-password')), 300, scrollable: scroll);
    await tester.enterText(find.byKey(const Key('current-password')), 'correct horse battery');
    await tester.enterText(find.byKey(const Key('new-password')), 'a new long password');
    await tester.tap(find.byKey(const Key('change-password')));
    await tester.pumpAndSettle();
    expect(anubi.password, 'a new long password');
    expect(find.text('Password changed.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('current-password')), 'wrong');
    await tester.enterText(find.byKey(const Key('new-password')), 'another long password');
    await tester.tap(find.byKey(const Key('change-password')));
    await tester.pumpAndSettle();
    expect(anubi.password, 'a new long password');
    expect(find.textContaining('wrong password'), findsOneWidget);
  });

  testWidgets('the gear menu opens General, Modules and About; About lists the server and external modules', (tester) async {
    await start(tester);
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Impostazioni'), findsNothing);
    expect(find.text('Notifications'), findsNothing);
    expect(find.text('Log'), findsNothing);
    await tester.tap(find.byKey(const Key('settings-menu')));
    await tester.pumpAndSettle();
    expect(find.text('General'), findsOneWidget);
    expect(find.text('Modules'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
    expect(find.text('Log'), findsOneWidget);
    await tester.tap(find.text('Modules'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.modules);
    expect(find.text('General'), findsOneWidget);
    expect(find.text('imap'), findsOneWidget);
    expect(find.text('database'), findsNothing);

    await tester.tap(find.byKey(const Key('settings-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.about);
    expect(find.text('INSTALLED MODULES'), findsOneWidget);
    expect(find.text('imap'), findsOneWidget);
    expect(find.text('chat'), findsOneWidget);
    expect(find.text('database'), findsNothing);
    expect(find.text('Anubi'), findsWidgets);
    expect(find.text('0.3.0'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('General'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.settings);
    expect(find.text('Language'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log'));
    await tester.pumpAndSettle();
    expect(app.page, AppPage.logs);
    expect(find.text('No log lines.'), findsOneWidget);
  });

  testWidgets('skills are read, edited, created and deleted', (tester) async {
    await start(tester);
    app.go(AppPage.skills);
    await tester.pumpAndSettle();
    expect(find.text('email-reply'), findsOneWidget);
    expect(find.text('How to answer emails'), findsOneWidget);

    await tester.tap(find.text('email-reply'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('skill-content')), '---\nname: email-reply\ndescription: Shorter replies\n---\n\nBe brief.\n');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(anubi.skillFiles['email-reply'], contains('Be brief.'));
    expect(find.text('Shorter replies'), findsOneWidget);

    await tester.tap(find.text('New skill'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('skill-name')), 'quotes');
    await tester.enterText(find.byKey(const Key('skill-content')), '---\nname: quotes\ndescription: How to quote\n---\n\nUse prices.\n');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(anubi.skillFiles.containsKey('quotes'), isTrue);
    expect(find.text('quotes'), findsOneWidget);
    expect(find.text('How to quote'), findsOneWidget);

    await tester.tap(find.text('quotes'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(anubi.skillFiles.containsKey('quotes'), isFalse);
    expect(find.text('quotes'), findsNothing);
  });

  testWidgets('logs and cloud consultations show what the agent serves', (tester) async {
    await start(tester, seed: (a) {
      a.logLines.addAll(['info: started', 'info: done']);
      a.consultations.add(makeConsultation(1, 'How to reason?', answer: 'Step by step', reasons: 'generic'));
    });
    app.go(AppPage.logs);
    await tester.pumpAndSettle();
    expect(tester.widget<SelectableText>(find.byType(SelectableText)).data, contains('info: done'));

    app.go(AppPage.consultations);
    await tester.pumpAndSettle();
    expect(find.text('How to reason?'), findsOneWidget);
    expect(find.text('Why: generic'), findsOneWidget);
    expect(find.text('Answer: Step by step'), findsOneWidget);
  });

  testWidgets('the top bar search asks the core and finds runs not loaded yet', (tester) async {
    await start(tester, seed: (a) {
      for (var i = 0; i < 50; i++) {
        a.runs.add(makeRun(100 - i, 'Recent run $i'));
      }
      a.runs.add(makeRun(1, 'Older zebra report'));
    });
    expect(app.current!.runs, hasLength(50));
    await tester.enterText(find.byType(TextField).first, 'zebra');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(app.page, AppPage.activity);
    expect(find.text('Older zebra report'), findsOneWidget);
    expect(find.text('Recent run 0'), findsNothing);
  });

  testWidgets('a notification tied to a run shows on its page', (tester) async {
    await start(tester, seed: (a) {
      a.runs.add(makeRun(5, 'Check the invoices', origin: 'api'));
      a.notifications.add(makeNotification(1, 'Halfway through the report', source: 'agent', runId: 5));
    });
    app.openRun(5);
    await tester.pumpAndSettle();
    expect(find.text('UPDATES'), findsOneWidget);
    expect(find.text('Halfway through the report'), findsOneWidget);
  });
}
