import 'dart:convert';

import 'package:famulus_app/api/client.dart';
import 'package:famulus_app/api/models.dart';
import 'package:famulus_app/api/sse.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('SSE', () {
    test('events end at a blank line; comments are skipped; data lines join', () async {
      final lines = Stream.fromIterable([
        ': connected',
        '',
        'id: 1',
        'event: run.queued',
        'data: {"runId": 3}',
        '',
        ': ping',
        'event: run.text',
        'data: one',
        'data: two',
        '',
      ]);
      final events = await lines.transform(const SseParser()).toList();
      expect(events.map((e) => e.name), ['run.queued', 'run.text']);
      expect(events.first.json, {'runId': 3});
      expect(events.last.data, 'one\ntwo');
    });

    test('a byte stream split anywhere gives the same events', () async {
      const raw = 'event: run.finished\ndata: {"runId": 7}\n\n';
      final bytes = utf8.encode(raw);
      final chunks = Stream.fromIterable([bytes.sublist(0, 9), bytes.sublist(9, 25), bytes.sublist(25)]);
      final events = await parseEventStream(chunks).toList();
      expect(events.single.json, {'runId': 7});
    });
  });

  test('base URLs get a scheme and lose trailing slashes and /api/v1', () {
    expect(normalizeBaseUrl('famulus.local:3000/'), 'http://famulus.local:3000');
    expect(normalizeBaseUrl(' https://a.example/api/v1/ '), 'https://a.example');
  });

  group('HTTP API', () {
    late List<http.Request> sent;

    HttpAgentApi api(Map<String, Object> Function(http.Request) answer, {int code = 200}) {
      sent = [];
      return HttpAgentApi('http://agent.test', 'fam_x', client: MockClient((req) async {
        sent.add(req);
        return http.Response(jsonEncode(answer(req)), code, headers: {'content-type': 'application/json'});
      }));
    }

    test('status reads the instance and the modules', () async {
      final s = await api((_) => {
            'version': '0.3.0',
            'instance': {'id': 'KEY', 'name': 'Anubi', 'owner': 'BadStorm'},
            'model': 'qwen4',
            'modules': [
              {'name': 'imap', 'health': {'state': 'ok'}},
              {'name': 'odoo', 'health': {'state': 'error', 'message': 'login failed'}},
            ],
            'openRequests': 1,
          }).status();
      expect(sent.single.headers['authorization'], 'Bearer fam_x');
      expect(sent.single.url.path, '/api/v1/status');
      expect(s.instanceId, 'KEY');
      expect(s.name, 'Anubi');
      expect(s.problems.single.message, 'login failed');
    });

    test('runs and requests', () async {
      final a = api((req) => req.url.path.endsWith('/runs')
          ? {
              'runs': [
                {'id': 1, 'status': 'waiting_owner', 'origin': 'email_assistant', 'title': 'Nome Bar', 'prompt': 'p', 'answer': '',
                 'workspace': {'id': 1, 'key': 'email:x', 'name': 'BadStorm Developer'}, 'createdAt': '2026-12-18T13:13:00.000Z'},
              ],
            }
          : {
              'requests': [
                {'id': 4, 'kind': 'approval', 'status': 'open', 'message': 'Approval needed: Send',
                 'questions': [{'id': 'decision', 'question': 'Send', 'options': [{'value': 'approve', 'label': 'Approve'}]}],
                 'run': {'id': 1, 'origin': 'email_assistant'}, 'createdAt': '2026-12-18T13:15:00.000Z'},
              ],
            });
      final runs = await a.runs(limit: 5);
      expect(sent.last.url.queryParameters['limit'], '5');
      expect(runs.single.status, RunStatus.waitingOwner);
      expect(runs.single.workspaceName, 'BadStorm Developer');
      expect(originLabel(runs.single.origin), 'Email');
      final reqs = await a.requests();
      expect(reqs.single.approval, isTrue);
      expect(reqs.single.runId, 1);
    });

    test('runs come as summary rows; an agent without them gets the full runs', () async {
      final summary = api((_) => {
            'runs': [
              {'id': 7, 'status': 'done', 'origin': 'chat', 'originLabel': 'Talk', 'request': 'Make the report', 'answer': 'Done.',
               'written': 2, 'workspace': {'id': 4, 'key': 'chat:x', 'name': 'x'}, 'createdAt': '2026-12-18T13:13:00.000Z',
               'decision': {'action': 'Send', 'approved': true, 'status': 'answered'}},
            ],
          });
      final rows = await summary.runs(limit: 10, before: 50);
      expect(sent.single.url.queryParameters, {'limit': '10', 'before': '50', 'view': 'summary'});
      expect(rows.single.prompt, 'Make the report');
      expect(rows.single.writtenCount, 2);
      expect(rows.single.originName, 'Talk');
      expect(rows.single.workspaceId, 4);
      expect(rows.single.decision!.approved, isTrue);

      sent = [];
      final old = HttpAgentApi('http://agent.test', 'fam_x', client: MockClient((req) async {
        sent.add(req);
        if (req.url.queryParameters['view'] == 'summary') return http.Response('{"error":"unknown view"}', 400);
        return http.Response(jsonEncode({'runs': []}), 200);
      }));
      await old.runs();
      await old.runs();
      expect([for (final r in sent) r.url.queryParameters['view']], ['summary', null, null]);
    });

    test('a run lists the files it wrote and the runs that continue it', () async {
      final r = await api((_) => {
            'id': 7, 'status': 'done', 'origin': 'api', 'prompt': 'p', 'answer': 'a', 'createdAt': '2026-12-18T13:13:00.000Z',
            'workspace': {'id': 4, 'key': 'api:tasks', 'name': 'tasks'},
            'children': [{'id': 9, 'status': 'running', 'createdAt': '2026-12-18T14:00:00.000Z'}],
            'written': [{'path': 'request-1/report.pdf', 'name': 'report.pdf', 'size': 2048, 'modifiedAt': '2026-12-18T13:20:00.000Z'}],
          }).run(7);
      expect(r.children.single.id, 9);
      expect(r.children.single.status, RunStatus.running);
      expect(r.written.single.folder, 'request-1');
      expect(r.writtenCount, 1);
      expect(r.finished, isTrue);
    });

    test('a follow-up and a task carry their files in base64', () async {
      final a = api((_) => {'id': 12}, code: 201);
      final id = await a.followUp(7, 'more formal', attachments: const [Attachment(name: 'logo.png', bytes: [1, 2, 3], mimeType: 'image/png')]);
      expect(id, 12);
      expect(sent.single.url.path, '/api/v1/runs/7/follow-up');
      expect(jsonDecode(sent.single.body), {
        'prompt': 'more formal',
        'attachments': [{'name': 'logo.png', 'data': 'AQID', 'mimeType': 'image/png'}],
      });
      await a.startRun('hello');
      expect(jsonDecode(sent.last.body), {'workspace': 'app:tasks', 'prompt': 'hello'});
    });

    test('a download asks for the path with each part encoded', () async {
      sent = [];
      final a = HttpAgentApi('http://agent.test', 'fam_x', client: MockClient((req) async {
        sent.add(req);
        return http.Response.bytes([1, 2], 200);
      }));
      expect(await a.download(4, 'request 1/r&d.pdf'), [1, 2]);
      expect(sent.single.url.toString(), 'http://agent.test/api/v1/workspaces/4/files/request%201/r%26d.pdf');
    });

    test('an answer posts the chosen values and the note', () async {
      final a = api((_) => {'answered': 4});
      await a.answer(4, const [OwnerAnswer(id: 'decision', values: ['approve'], text: ' ok ')]);
      expect(sent.single.url.path, '/api/v1/requests/4/answer');
      expect(jsonDecode(sent.single.body), {
        'answers': [
          {'id': 'decision', 'values': ['approve'], 'text': 'ok'},
        ],
      });
    });

    test('notifications: listed with the unread count, read one and all; an older agent gives none', () async {
      final a = api((req) {
        if (req.url.path.endsWith('/notifications')) {
          return {
            'notifications': [
              {'id': 2, 'text': 'Downloading 1/2', 'source': 'downloader', 'runId': null, 'createdAt': '2026-12-18T13:20:00.000Z', 'readAt': null},
              {'id': 1, 'text': 'Order 42 imported', 'source': 'agent', 'runId': 5, 'createdAt': '2026-12-18T13:10:00.000Z', 'readAt': '2026-12-18T13:15:00.000Z'},
            ],
            'unread': 1,
          };
        }
        if (req.url.path.endsWith('/notifications/2/read')) {
          return {
            'notification': {'id': 2, 'text': 'Downloading 1/2', 'source': 'downloader', 'createdAt': '2026-12-18T13:20:00.000Z', 'readAt': '2026-12-18T13:30:00.000Z'},
          };
        }
        return {'read': 1};
      });
      final feed = await a.notifications();
      expect(sent.single.url.queryParameters['limit'], '50');
      expect(feed.unread, 1);
      expect(feed.items.map((n) => n.text), ['Downloading 1/2', 'Order 42 imported']);
      expect(feed.items.first.unread, isTrue);
      expect(feed.items.last.runId, 5);
      expect(feed.items.last.unread, isFalse);
      final read = await a.readNotification(2);
      expect(read.unread, isFalse);
      expect(sent.last.url.path, '/api/v1/notifications/2/read');
      await a.readAllNotifications();
      expect(sent.last.url.path, '/api/v1/notifications/read-all');

      var calls = 0;
      final older = HttpAgentApi('http://agent.test', 'fam_x', client: MockClient((req) async {
        calls++;
        return http.Response(jsonEncode({'error': 'route not found'}), 404);
      }));
      final none = await older.notifications();
      expect([none.items, none.unread], <Object?>[[], 0]);
      expect((await older.notifications()).items, isEmpty);
      expect(calls, 1, reason: 'an older agent is asked only once');
    });


    test('config returns the section values, not the envelope', () async {
      final values = await api((_) => {
            'path': '/data/config.yaml',
            'config': {
              'downloader': {'srv_root': '/srv/storage', 'quality': 720},
              'ai': {'openai_base_url': 'https://models.example/v1'},
            },
          }).config();
      expect(values['downloader'], {'srv_root': '/srv/storage', 'quality': 720});
      expect(values['ai'], {'openai_base_url': 'https://models.example/v1'});
      expect(values.containsKey('path'), isFalse);
    });

    test('tokens, password change, logs and consultations', () async {
      final a = api((req) {
        if (req.url.path.endsWith('/tokens')) {
          return {
            'tokens': [
              {'id': 2, 'device': 'spx', 'createdAt': '2026-12-18T13:00:00.000Z', 'lastUsedAt': '2026-12-18T13:10:00.000Z', 'revokedAt': null},
              {'id': 1, 'device': 'old phone', 'createdAt': '2026-12-18T12:00:00.000Z', 'lastUsedAt': null, 'revokedAt': '2026-12-18T12:30:00.000Z'},
            ],
          };
        }
        if (req.url.path.endsWith('/owner/password')) return {'changed': true};
        if (req.url.path.endsWith('/logs')) return {'lines': ['info: started', 'info: done']};
        if (req.url.path.endsWith('/consultations')) {
          return {
            'consultations': [
              {'id': 1, 'source': 'tool', 'status': 'answered', 'question': 'How?', 'answer': 'Like this', 'reasons': null, 'createdAt': '2026-12-18T13:00:00.000Z'},
            ],
          };
        }
        return {};
      });
      final tokens = await a.tokens();
      expect(tokens.map((t) => t.device), ['spx', 'old phone']);
      expect(tokens.first.active, isTrue);
      expect(tokens.first.lastUsedAt, isNotNull);
      expect(tokens.last.active, isFalse);

      await a.changePassword(current: 'old password', password: 'a new long password');
      expect(sent.last.url.path, '/api/v1/owner/password');
      expect(jsonDecode(sent.last.body), {'current_password': 'old password', 'new_password': 'a new long password'});

      expect(await a.logs(lines: 50), ['info: started', 'info: done']);
      expect(sent.last.url.queryParameters['lines'], '50');
      final consults = await a.consultations(limit: 10);
      expect(consults.single.question, 'How?');
      expect(consults.single.answer, 'Like this');
      expect(sent.last.url.queryParameters['limit'], '10');
    });

    test('skills content, save and delete; runs search', () async {
      final a = api((req) {
        if (req.url.path.endsWith('/runs/search')) {
          return {
            'runs': [
              {'id': 9, 'status': 'done', 'origin': 'api', 'originLabel': 'App', 'title': 'Old zebra report', 'request': 'find the zebra', 'answer': '', 'workspace': {'id': 1, 'key': 'api:tasks', 'name': 'tasks'}, 'createdAt': '2026-12-18T13:00:00.000Z'},
            ],
          };
        }
        if (req.url.path.endsWith('/skills/email-reply')) {
          if (req.method == 'GET') return {'name': 'email-reply', 'content': '---\ndescription: Reply\n---\n'};
          if (req.method == 'DELETE') return {'deleted': 'email-reply'};
          return {'saved': 'email-reply'};
        }
        return {};
      });
      expect(await a.skill('email-reply'), '---\ndescription: Reply\n---\n');
      await a.saveSkill('quotes', '---\ndescription: Quotes\n---\n\nUse the list.\n');
      expect(sent.last.method, 'PUT');
      expect(sent.last.url.path, '/api/v1/skills/quotes');
      expect(jsonDecode(sent.last.body), {'content': '---\ndescription: Quotes\n---\n\nUse the list.\n'});
      await a.deleteSkill('email-reply');
      expect(sent.last.method, 'DELETE');
      expect(sent.last.url.path, '/api/v1/skills/email-reply');

      final found = await a.searchRuns('zebra', limit: 10);
      expect(sent.last.url.path, '/api/v1/runs/search');
      expect(sent.last.url.queryParameters, {'q': 'zebra', 'limit': '10'});
      expect(found.single.id, 9);
      expect(found.single.headline, 'Old zebra report');
    });

    test("an error carries the agent's message and status", () async {
      final a = api((_) => {'error': 'a valid device token is needed'}, code: 401);
      await expectLater(a.status(), throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)));
    });

    test('no answer at all is unreachable', () async {
      final a = HttpAgentApi('http://agent.test', 't', client: MockClient((_) => throw http.ClientException('refused')));
      await expectLater(a.status(), throwsA(isA<ApiException>().having((e) => e.unreachable, 'unreachable', isTrue)));
    });
  });
}
