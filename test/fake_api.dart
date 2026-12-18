import 'dart:async';

import 'package:famulus_app/api/client.dart';
import 'package:famulus_app/api/models.dart';
import 'package:famulus_app/api/sse.dart';

/// An agent held in memory: its status, runs and requests, and what the app sent it.
class FakeAgent {
  FakeAgent({
    required this.id,
    required this.name,
    this.owner = 'BadStorm',
    this.password = 'correct horse battery',
    List<Run>? runs,
    List<OwnerRequest>? requests,
    List<AppNotification>? notifications,
    List<DeviceToken>? tokens,
    List<Consultation>? consultations,
    List<String>? logLines,
    Map<String, String>? skillFiles,
  })  : runs = runs ?? [],
        requests = requests ?? [],
        notifications = notifications ?? [],
        tokens = tokens ?? [],
        consultations = consultations ?? [],
        logLines = logLines ?? [],
        skillFiles = skillFiles ?? {
          'email-reply': '---\nname: email-reply\ndescription: How to answer emails\n---\n\nAnswer briefly.\n'
        };

  final String id;
  final String name;
  final String owner;
  String password;
  final List<Run> runs;
  final List<OwnerRequest> requests;
  final List<AppNotification> notifications;
  final List<DeviceToken> tokens;
  final List<Consultation> consultations;
  final List<String> logLines;
  final Map<String, String> skillFiles;
  final List<(int, List<OwnerAnswer>?)> answers = [];
  final List<String> tasks = [];
  final List<List<Attachment>> sent = [];
  final List<(int, String)> followUps = [];
  final List<int> cancelled = [];
  final List<RecentFile> files = [];
  final Map<String, List<WorkspaceFile>> folders = {};
  final Map<String, Object?> saved = {};
  final List<(String, String, Object?)> actions = [];
  int restarts = 0;
  Map<String, dynamic> config = {
    'ai': {
      'provider': 'pi',
      'openai_base_url': 'https://models.example/v1',
      'openai_model_id': 'qwen',
      'openai_provider_id': 'openai',
      'model_name': 'openai/qwen',
    },
    'identity': {'name': 'Anubi', 'owner': 'BadStorm'},
    'workspaces_dir': '/data/workspaces',
    'mail': {'host': 'imap.example.com', 'user': 'developer@badstorm.xyz', 'password': '***', 'ignore_senders': ['noreply@example.com']},
    'runs': {'max_parallel': 1},
  };
  final List<int> revoked = [];
  final events = StreamController<ServerEvent>.broadcast();
  int _tokens = 0;

  AgentStatus get status => AgentStatus(
        version: '0.3.0',
        instanceId: id,
        name: name,
        owner: owner,
        model: 'qwen4-35b',
        modules: const [ModuleHealth(name: 'email_assistant', state: 'ok'), ModuleHealth(name: 'chat', state: 'ok')],
        openRequests: requests.where((r) => r.open).length,
      );
}

class FakeConnector implements AgentConnector {
  FakeConnector(List<FakeAgent> agents) : agents = {for (final a in agents) 'http://${a.name.toLowerCase()}.test': a};

  final Map<String, FakeAgent> agents;

  @override
  Future<TokenGrant> requestToken(String baseUrl, String password, String device) async {
    final agent = agents[normalizeBaseUrl(baseUrl)];
    if (agent == null) throw const ApiException(null, 'connection refused');
    if (password != agent.password) throw const ApiException(401, 'wrong password');
    agent._tokens++;
    return TokenGrant(agent._tokens, 'fam_${agent.name}_${agent._tokens}');
  }

  @override
  AgentApi open(String baseUrl, String token) => FakeApi(agents[normalizeBaseUrl(baseUrl)]!);
}

class FakeApi implements AgentApi {
  FakeApi(this.agent);

  final FakeAgent agent;

  @override
  Future<AgentStatus> status() async => agent.status;

  @override
  Future<List<Run>> runs({int limit = 50, int? before}) async =>
      agent.runs.where((r) => before == null || r.id < before).take(limit).toList();

  @override
  Future<Run> run(int id) async => agent.runs.firstWhere((r) => r.id == id);

  @override
  Future<List<RunEvent>> runEvents(int id) async => const [];

  @override
  Future<List<OwnerRequest>> requests({String status = 'open'}) async => agent.requests.where((r) => r.status == status).toList();

  @override
  Future<void> answer(int requestId, List<OwnerAnswer>? answers) async {
    agent.answers.add((requestId, answers));
    agent.requests.removeWhere((r) => r.id == requestId);
  }

  @override
  Future<NotificationFeed> notifications({int limit = 50, int? before, int? runId}) async {
    final items = agent.notifications
        .where((n) => (before == null || n.id < before) && (runId == null || n.runId == runId))
        .toList()
      ..sort((a, b) => b.id.compareTo(a.id));
    return NotificationFeed(items.take(limit).toList(), agent.notifications.where((n) => n.unread).length);
  }

  @override
  Future<AppNotification> readNotification(int id) async {
    final i = agent.notifications.indexWhere((n) => n.id == id);
    if (i < 0) throw const ApiException(404, 'notification not found');
    final n = agent.notifications[i];
    if (n.unread) agent.notifications[i] = n.copyWith(readAt: DateTime.now());
    return agent.notifications[i];
  }

  @override
  Future<void> readAllNotifications() async {
    final now = DateTime.now();
    for (var i = 0; i < agent.notifications.length; i++) {
      if (agent.notifications[i].unread) agent.notifications[i] = agent.notifications[i].copyWith(readAt: now);
    }
  }

  @override
  Future<int> startRun(String prompt, {String workspace = 'app:tasks', List<Attachment> attachments = const []}) async {
    agent.tasks.add(prompt);
    agent.sent.add(attachments);
    final id = agent.runs.length + 100;
    agent.runs.insert(0, makeRun(id, prompt, status: RunStatus.queued, origin: 'api'));
    return id;
  }

  @override
  Future<int> followUp(int runId, String prompt, {List<Attachment> attachments = const []}) async {
    agent.followUps.add((runId, prompt));
    agent.sent.add(attachments);
    final id = agent.runs.length + 100;
    agent.runs.insert(0, makeRun(id, prompt, status: RunStatus.queued, origin: 'api', parent: runId));
    return id;
  }

  @override
  Future<void> cancelRun(int runId) async => agent.cancelled.add(runId);

  @override
  Future<List<Workspace>> workspaces() async => const [Workspace(id: 3, key: 'email:developer@badstorm.xyz', name: 'badstorm-developer')];

  @override
  Future<List<RecentFile>> recentFiles({int limit = 30, DateTime? before}) async => agent.files.take(limit).toList();

  @override
  Future<List<WorkspaceFile>> folder(int workspaceId, String path) async => agent.folders[path] ?? const [];

  @override
  Future<List<int>> download(int workspaceId, String path) async => const [104, 105];

  @override
  Future<List<NamedItem>> skills() async => [
        for (final MapEntry(key: name, value: content) in agent.skillFiles.entries)
          NamedItem(name, RegExp(r'^description:\s*(.+)$', multiLine: true).firstMatch(content)?.group(1)?.trim() ?? ''),
      ];

  @override
  Future<String> skill(String name) async => agent.skillFiles[name] ?? (throw const ApiException(404, 'skill not found'));

  @override
  Future<void> saveSkill(String name, String content) async {
    if (!RegExp(r'^---\s*\n[\s\S]*?\bdescription:', multiLine: true).hasMatch(content)) {
      throw const ApiException(400, 'a skill starts with a front matter that has a description');
    }
    agent.skillFiles[name] = content;
  }

  @override
  Future<void> deleteSkill(String name) async {
    if (agent.skillFiles.remove(name) == null) throw const ApiException(404, 'skill not found');
  }

  @override
  Future<List<Run>> searchRuns(String query, {int limit = 20}) async {
    final q = query.toLowerCase();
    return agent.runs
        .where((r) => r.status == RunStatus.done && '${r.headline}\n${r.prompt}\n${r.answer}\n${r.workspaceName}'.toLowerCase().contains(q))
        .take(limit)
        .toList();
  }

  @override
  Future<List<ModuleInfo>> modules() async => [
        ModuleInfo.fromJson({
          'name': 'database',
          'description': 'The SQLite database',
          'loaded': true,
          'health': {'state': 'ok'},
        }),
        ModuleInfo.fromJson({
          'name': 'imap',
          'description': 'Reads the mailbox',
          'loaded': true,
          'health': {'state': 'ok'},
          'configSection': 'mail',
          'actions': [
            {'name': 'check', 'title': 'Check the mailbox'},
          ],
        }),
        ModuleInfo.fromJson({
          'name': 'chat',
          'description': 'Talks with the owner',
          'loaded': true,
          'health': {'state': 'error', 'message': 'no channel'},
          'actions': [
            {
              'name': 'test',
              'title': 'Send a test message',
              'input': {'type': 'object', 'properties': {'text': {'type': 'string', 'title': 'Text'}}},
            },
          ],
        }),
      ];

  @override
  Future<Object?> runAction(String module, String action, {Object? input}) async {
    agent.actions.add((module, action, input));
    return {'ok': true, 'messages': 12};
  }

  @override
  Future<List<ConfigSection>> configSchema() async => [
        ConfigSection.fromJson({
          'section': 'workspaces_dir',
          'title': 'Workspaces folder',
          'description': 'Where the workspaces folders go.',
          'schema': {'type': 'string', 'title': 'Folder'},
        }),
        ConfigSection.fromJson({
          'section': 'ai',
          'title': 'Model',
          'schema': {
            'type': 'object',
            'properties': {
              'provider': {'type': 'string', 'title': 'Agent harness', 'default': 'pi', 'enum': ['pi']},
              'openai_base_url': {'type': 'string', 'title': 'Server URL'},
              'openai_model_id': {'type': 'string', 'title': 'Model id'},
              'openai_provider_id': {'type': 'string', 'title': 'Provider id'},
              'model_name': {'type': 'string', 'title': 'Model reference'},
            },
          },
        }),
        ConfigSection.fromJson({
          'section': 'identity',
          'title': 'Identity',
          'schema': {
            'type': 'object',
            'properties': {
              'name': {'type': 'string', 'title': "The agent's name", 'default': 'Famulus'},
              'owner': {'type': 'string', 'title': "The owner's name"},
            },
          },
        }),
        ConfigSection.fromJson({
          'section': 'mail',
          'title': 'Email',
          'module': 'imap',
          'description': 'The mailbox the agent reads.',
          'schema': {
            'type': 'object',
            'properties': {
              'host': {'type': 'string', 'title': 'IMAP host', 'description': 'The IMAP server address'},
              'user': {'type': 'string', 'title': 'User'},
              'password': {'type': 'string', 'title': 'Password', 'writeOnly': true},
              'tls': {'type': 'boolean', 'title': 'TLS', 'default': true},
              'port': {'type': 'integer', 'title': 'Port', 'default': 993},
              'folder': {'type': 'string', 'title': 'Folder', 'enum': ['INBOX', 'Archive']},
              'ignore_senders': {'type': 'array', 'title': 'Senders to ignore', 'items': {'type': 'string'}},
            },
          },
        }),
        ConfigSection.fromJson({
          'section': 'runs',
          'title': 'Runs',
          'schema': {
            'type': 'object',
            'properties': {
              'max_parallel': {'type': 'integer', 'title': 'Runs at once', 'default': 1},
              'cloud': {
                'type': 'object',
                'title': 'Cloud consult',
                'properties': {'model_id': {'type': 'string', 'title': 'Model id'}},
              },
            },
          },
        }),
      ];

  @override
  Future<Map<String, dynamic>> config() async => agent.config;

  @override
  Future<void> saveSection(String section, Object? value) async {
    agent.saved[section] = value;
    agent.config[section] = value;
  }

  @override
  Future<void> restart() async => agent.restarts++;

  @override
  Future<List<DeviceToken>> tokens() async => List.of(agent.tokens);

  @override
  Future<void> changePassword({required String current, required String password}) async {
    if (current != agent.password) throw const ApiException(401, 'wrong password');
    if (password.length < 12) throw const ApiException(400, 'the password needs at least 12 characters');
    agent.password = password;
  }

  @override
  Future<void> revokeToken(int id) async {
    agent.revoked.add(id);
    final i = agent.tokens.indexWhere((t) => t.id == id);
    if (i >= 0 && agent.tokens[i].active) agent.tokens[i] = agent.tokens[i].copyWith(revokedAt: DateTime.now());
  }

  @override
  Future<List<String>> logs({int lines = 200}) async =>
      agent.logLines.length > lines ? agent.logLines.sublist(agent.logLines.length - lines) : List.of(agent.logLines);

  @override
  Future<List<Consultation>> consultations({int limit = 50}) async => agent.consultations.take(limit).toList();

  @override
  Stream<ServerEvent> events() => agent.events.stream;

  @override
  void close() {}
}

Run makeRun(int id, String title, {RunStatus status = RunStatus.done, String origin = 'email_assistant', String answer = '', int? parent}) => Run(
      id: id,
      status: status,
      origin: origin,
      title: title,
      prompt: title,
      answer: answer,
      workspaceName: 'chat',
      workspaceId: 3,
      parentRunId: parent,
      createdAt: DateTime.now(),
    );

OwnerRequest approval(int id, int runId, String action, {String detail = ''}) => OwnerRequest(
      id: id,
      approval: true,
      status: 'open',
      message: 'Approval needed: $action',
      questions: [
        OwnerQuestion(id: 'decision', question: action, detail: detail, options: const [
          QuestionOption(value: 'approve', label: 'Approve'),
          QuestionOption(value: 'reject', label: 'Reject'),
        ]),
      ],
      runId: runId,
      origin: 'email_assistant',
      createdAt: DateTime.now(),
    );

AppNotification makeNotification(int id, String text, {String source = 'odoo', int? runId, bool read = false}) =>
    AppNotification(
      id: id,
      text: text,
      source: source,
      runId: runId,
      createdAt: DateTime.now(),
      readAt: read ? DateTime.now() : null,
    );

DeviceToken makeToken(int id, String device, {bool revoked = false}) => DeviceToken(
      id: id,
      device: device,
      createdAt: DateTime.now(),
      lastUsedAt: null,
      revokedAt: revoked ? DateTime.now() : null,
    );

Consultation makeConsultation(int id, String question,
        {String source = 'tool', String status = 'answered', String? answer, String? reasons}) =>
    Consultation(
      id: id,
      createdAt: DateTime.now(),
      source: source,
      status: status,
      question: question,
      answer: answer,
      reasons: reasons,
    );
