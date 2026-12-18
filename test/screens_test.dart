// Screenshots of every page, in light and dark, with real fonts: `flutter test --tags screens --update-goldens`.
// They are for looking at the app without opening it, and for catching a change in its look. Off by default, since
// they depend on the fonts of the machine that makes them: FAMULUS_SCREENS=1 turns them on.
@Tags(['screens'])
library;

import 'dart:io';

import 'package:famulus_app/api/client.dart';
import 'package:famulus_app/api/models.dart';
import 'package:famulus_app/app.dart';
import 'package:famulus_app/state/app_state.dart';
import 'package:famulus_app/state/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

final _on = Platform.environment['FAMULUS_SCREENS'] == '1';

/// The fonts the screenshots are drawn with, under the names the app asks for. Missing files are skipped.
Future<void> _loadFonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '';
  final families = {
    'Roboto': [
      '/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf',
      '/usr/share/fonts/truetype/noto/NotoSans-Medium.ttf',
      '/usr/share/fonts/truetype/noto/NotoSans-SemiBold.ttf',
      '/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf',
    ],
    'JetBrains Mono': [
      '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf',
    ],
    'MaterialIcons': ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'],
  };
  for (final MapEntry(key: family, value: files) in families.entries) {
    final loader = FontLoader(family);
    for (final f in files.where((f) => File(f).existsSync())) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }
}

class _ScreensApi extends FakeApi {
  _ScreensApi(super.agent);

  @override
  Future<Run> run(int id) async {
    final r = await super.run(id);
    if (id != 39) return r;
    final at = DateTime.now().subtract(const Duration(minutes: 52));
    return Run(
      id: r.id,
      status: r.status,
      origin: r.origin,
      title: r.title,
      prompt: 'Invoice 2026/118 from ACME: please file it and remind them of the payment.',
      answer: r.answer,
      workspaceName: r.workspaceName,
      workspaceId: 3,
      createdAt: r.createdAt,
      finishedAt: r.finishedAt,
      written: [
        WorkspaceFile(path: 'invoices/2026-118-acme.pdf', name: '2026-118-acme.pdf', size: 184320, modifiedAt: at),
        WorkspaceFile(path: 'drafts/payment-reminder.md', name: 'payment-reminder.md', size: 1240, modifiedAt: at),
      ],
      children: [(id: 42, status: RunStatus.done, createdAt: at.add(const Duration(minutes: 20)))],
    );
  }

  @override
  Future<List<RunEvent>> runEvents(int id) async {
    final at = DateTime.now().subtract(const Duration(minutes: 3));
    return [
      RunEvent(at: at, type: 'tool_start', data: const {'name': 'read'}),
      RunEvent(at: at, type: 'tool_start', data: const {'name': 'email_search'}),
      RunEvent(at: at, type: 'tool_start', data: const {'name': 'write'}),
      RunEvent(at: at, type: 'approval', data: const {'status': 'open', 'action': 'Send the reply'}),
    ];
  }
}

class _ScreensConnector extends FakeConnector {
  _ScreensConnector(super.agents);

  @override
  AgentApi open(String baseUrl, String token) => _ScreensApi(agents[normalizeBaseUrl(baseUrl)]!);
}

Run _run(int id, String title,
    {RunStatus status = RunStatus.done, String origin = 'email_assistant', int minutesAgo = 0, String answer = '', int written = 0}) {
  final at = DateTime.now().subtract(Duration(minutes: minutesAgo));
  return Run(
    id: id,
    status: status,
    origin: origin,
    title: title,
    prompt: title,
    answer: answer,
    workspaceName: origin == 'chat' ? 'chat' : 'developer@badstorm.xyz',
    workspaceId: 3,
    writtenCount: written,
    createdAt: at,
    finishedAt: status == RunStatus.done ? at.add(const Duration(minutes: 2)) : null,
  );
}

void main() {
  setUpAll(() async {
    if (_on) await _loadFonts();
    // As with a mouse: no keyboard focus rings on what the test taps.
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
  });

  Future<AppState> start(WidgetTester tester, {String theme = 'light', String language = 'en', bool empty = false}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final anubi = FakeAgent(id: 'KEY-A', name: 'Anubi', runs: [
      _run(41, 'Summary of the week for BadStorm', status: RunStatus.running, origin: 'chat', minutesAgo: 2),
      _run(40, 'Re: Offer for the new website', status: RunStatus.waitingOwner, minutesAgo: 14),
      _run(39, 'Invoice 2026/118 from ACME', minutesAgo: 55, answer: 'Filed the invoice and drafted the payment reminder.', written: 2),
      _run(38, 'What is 17 times 23?', origin: 'chat', minutesAgo: 120, answer: '17 × 23 = 391.'),
      _run(37, 'New lead from the website form', origin: 'odoo', minutesAgo: 300, answer: 'Created the lead in Odoo.'),
      _run(36, 'Meeting notes of Monday', status: RunStatus.error, origin: 'chat', minutesAgo: 1500),
    ], requests: [
      approval(1, 40, 'Send the reply to Mario Rossi: Re: Offer for the new website',
          detail: 'Hello Mario, thank you for the offer. We can start on the 12th, as agreed on the phone.'),
    ]);
    final minerva = FakeAgent(id: 'KEY-M', name: 'Minerva', owner: 'ACME', requests: [approval(9, 12, 'Send the reminder to ACME')]);
    final ago = DateTime.now().subtract(const Duration(minutes: 52));
    const ws = Workspace(id: 3, key: 'email:developer@badstorm.xyz', name: 'developer@badstorm.xyz');
    anubi.files.addAll([
      RecentFile(file: WorkspaceFile(path: 'invoices/2026-118-acme.pdf', name: '2026-118-acme.pdf', size: 184320, modifiedAt: ago), runId: 39, runTitle: 'Invoice 2026/118 from ACME', workspace: ws),
      RecentFile(file: WorkspaceFile(path: 'drafts/payment-reminder.md', name: 'payment-reminder.md', size: 1240, modifiedAt: ago), runId: 39, runTitle: 'Invoice 2026/118 from ACME', workspace: ws),
      RecentFile(file: WorkspaceFile(path: 'leads/website-form.json', name: 'website-form.json', size: 820, modifiedAt: ago.subtract(const Duration(hours: 4))), runId: 37, runTitle: 'New lead from the website form', workspace: ws),
    ]);
    anubi.folders[''] = [
      const WorkspaceFile(path: 'drafts', name: 'drafts', size: 0, dir: true),
      const WorkspaceFile(path: 'invoices', name: 'invoices', size: 0, dir: true),
      WorkspaceFile(path: 'NOTES.md', name: 'NOTES.md', size: 2210, modifiedAt: ago),
      WorkspaceFile(path: 'history.md', name: 'history.md', size: 15400, modifiedAt: ago),
    ];
    final storage = MemoryStorage();
    await storage.write('settings', {'language': language, 'theme': theme});
    final app = AppState(storage: storage, secrets: MemorySecrets(), connector: _ScreensConnector([anubi, minerva]), deviceName: 'test');
    await tester.runAsync(() async {
      await app.load();
      if (!empty) {
        await app.addAgent('minerva.test', minerva.password);
        await app.addAgent('anubi.test', anubi.password);
      }
    });
    await tester.pumpWidget(FamulusApp(state: app));
    await tester.pumpAndSettle();
    addTearDown(app.dispose);
    return app;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('screens/$name.png'));
  }

  for (final theme in ['light', 'dark']) {
    group(theme, () {
      testWidgets('home', (tester) async {
        await start(tester, theme: theme);
        await shot(tester, '$theme-home');
      });

      testWidgets('famulus menu', (tester) async {
        await start(tester, theme: theme);
        await tester.tap(find.byTooltip('Your famuli'));
        await shot(tester, '$theme-menu');
      });

      testWidgets('run', (tester) async {
        final app = await start(tester, theme: theme);
        app.openRun(40);
        await shot(tester, '$theme-run');
      });

      testWidgets('run that wrote files', (tester) async {
        final app = await start(tester, theme: theme);
        app.openRun(39);
        await shot(tester, '$theme-run-files');
      });

      testWidgets('workspace folder', (tester) async {
        final app = await start(tester, theme: theme);
        app.go(AppPage.workspaces);
        await tester.pumpAndSettle();
        await tester.tap(find.text('badstorm-developer'));
        await shot(tester, '$theme-workspace');
      });

      testWidgets('activity', (tester) async {
        final app = await start(tester, theme: theme);
        app.go(AppPage.activity);
        await shot(tester, '$theme-activity');
      });

      testWidgets('settings', (tester) async {
        final app = await start(tester, theme: theme);
        app.go(AppPage.settings);
        await shot(tester, '$theme-settings');
      });

      for (final (page, name) in [(AppPage.workspaces, 'workspaces'), (AppPage.skills, 'skills'), (AppPage.files, 'files')]) {
        testWidgets(name, (tester) async {
          final app = await start(tester, theme: theme);
          app.go(page);
          await shot(tester, '$theme-$name');
        });
      }

      testWidgets('add a famulus', (tester) async {
        final app = await start(tester, theme: theme);
        app.go(AppPage.settings);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add a famulus').last);
        await shot(tester, '$theme-add');
      });

      testWidgets('famulus settings', (tester) async {
        final app = await start(tester, theme: theme);
        app.go(AppPage.settings);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('CONFIGURATION'));
        await shot(tester, '$theme-settings-famulus');
      });

      testWidgets('config section', (tester) async {
        final app = await start(tester, theme: theme);
        app.go(AppPage.settings);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Email'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Email'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('IMAP host'));
        await shot(tester, '$theme-config-section');
      });

      testWidgets('welcome', (tester) async {
        await start(tester, theme: theme, empty: true);
        await shot(tester, '$theme-welcome');
      });
    }, skip: !_on);
  }

  testWidgets('home in Italian', (tester) async {
    await start(tester, language: 'it');
    await shot(tester, 'light-home-it');
  }, skip: !_on);
}
