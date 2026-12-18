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
