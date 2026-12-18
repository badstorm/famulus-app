// The Famulus client API (/api/v1). Every call needs a device token, except the one that gives tokens out.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'sse.dart';

class ApiException implements Exception {
  const ApiException(this.status, this.message);

  /// The HTTP status, or null when the agent did not answer.
  final int? status;
  final String message;

  bool get unreachable => status == null;

  @override
  String toString() => status == null ? message : 'HTTP $status: $message';
}

/// A device token the agent gave out (`POST /auth/token`).
class TokenGrant {
  const TokenGrant(this.id, this.token);

  final int id;
  final String token;
}

/// What the app asks of one agent. The HTTP one talks to a real agent; tests use a fake.
abstract class AgentApi {
  Future<AgentStatus> status();
  /// The latest runs, as summary rows; [before] is a run id, for the next page.
  Future<List<Run>> runs({int limit = 50, int? before});

  /// One run with its children and the files it wrote.
  Future<Run> run(int id);
  Future<List<RunEvent>> runEvents(int id);
  Future<List<OwnerRequest>> requests({String status = 'open'});
  Future<void> answer(int requestId, List<OwnerAnswer>? answers);

  /// Updates for the owner, newest first, with how many are unread; [runId] narrows them to one run.
  Future<NotificationFeed> notifications({int limit = 50, int? before, int? runId});
  Future<AppNotification> readNotification(int id);
  Future<void> readAllNotifications();
  Future<int> startRun(String prompt, {String workspace = 'app:tasks', List<Attachment> attachments = const []});

  /// The owner writes about a finished run; the id of the child run that continues it.
  Future<int> followUp(int runId, String prompt, {List<Attachment> attachments = const []});
  Future<void> cancelRun(int runId);
  /// Finished runs matching the core's full-text search, as summary rows.
  Future<List<Run>> searchRuns(String query, {int limit = 20});
  Future<List<Workspace>> workspaces();
  Future<List<NamedItem>> skills();

  /// One skill's SKILL.md content; saving with a new name creates it.
  Future<String> skill(String name);
  Future<void> saveSkill(String name, String content);
  Future<void> deleteSkill(String name);

  /// The files the latest runs wrote, newest first; [before] is the last one's time, for the next page.
  Future<List<RecentFile>> recentFiles({int limit = 30, DateTime? before});

  /// One folder of a workspace ('' is the workspace itself).
  Future<List<WorkspaceFile>> folder(int workspaceId, String path);
  Future<List<int>> download(int workspaceId, String path);

  /// The installed modules, with their health, config section and actions.
  Future<List<ModuleInfo>> modules();

  /// Runs a module's action; its result as the module gives it.
  Future<Object?> runAction(String module, String action, {Object? input});

  /// Every config section with its JSON Schema, and the values (secrets masked).
  Future<List<ConfigSection>> configSchema();
  Future<Map<String, dynamic>> config();

  /// Writes one section, validated by the agent; it applies after a restart.
  Future<void> saveSection(String section, Object? value);
  Future<void> restart();
  Future<List<DeviceToken>> tokens();
  Future<void> changePassword({required String current, required String password});
  Future<void> revokeToken(int id);

  /// The last lines of the agent's log, and the recent cloud consultations.
  Future<List<String>> logs({int lines = 200});
  Future<List<Consultation>> consultations({int limit = 50});

  /// The agent's live events; the stream ends when the connection drops.
  Stream<ServerEvent> events();
  void close();
}

/// Makes the API of one agent, and asks an agent for a token.
abstract class AgentConnector {
  Future<TokenGrant> requestToken(String baseUrl, String password, String device);
  AgentApi open(String baseUrl, String token);
}

/// The base URL as the app keeps it: a scheme, no trailing slash.
String normalizeBaseUrl(String input) {
  var url = input.trim();
  if (url.isEmpty) return url;
  if (!url.contains('://')) url = 'http://$url';
  while (url.endsWith('/')) {
    url = url.substring(0, url.length - 1);
  }
  if (url.endsWith('/api/v1')) url = url.substring(0, url.length - 7);
  return url;
}

class HttpConnector implements AgentConnector {
  HttpConnector({http.Client Function()? client}) : _client = client ?? http.Client.new;

  final http.Client Function() _client;

  @override
  Future<TokenGrant> requestToken(String baseUrl, String password, String device) async {
    final client = _client();
    try {
      final res = await client
          .post(Uri.parse('${normalizeBaseUrl(baseUrl)}/api/v1/auth/token'),
              headers: {'content-type': 'application/json'}, body: jsonEncode({'password': password, 'device': device}))
          .timeout(const Duration(seconds: 15));
      final body = _decode(res);
      return TokenGrant((body['id'] as num).toInt(), body['token'] as String);
    } on ApiException {
      rethrow;
    } catch (exc) {
      throw ApiException(null, '$exc');
    } finally {
      client.close();
    }
  }

  @override
  AgentApi open(String baseUrl, String token) => HttpAgentApi(normalizeBaseUrl(baseUrl), token, client: _client());
}

Map<String, dynamic> _decode(http.Response res) {
  Object? body;
  try {
    body = res.body.isEmpty ? const <String, dynamic>{} : jsonDecode(res.body);
  } catch (_) {
    body = null;
  }
  if (res.statusCode >= 400) {
    var message = body is Map && body['error'] != null ? '${body['error']}' : res.reasonPhrase ?? 'error';
    // A config section that does not validate: one message per problem.
    if (body is Map && body['errors'] is List && (body['errors'] as List).isNotEmpty) {
      message = '$message: ${(body['errors'] as List).join('; ')}';
    }
    throw ApiException(res.statusCode, message);
  }
  if (body is! Map<String, dynamic>) throw ApiException(res.statusCode, 'not a Famulus agent (no JSON answer)');
  return body;
}

class HttpAgentApi implements AgentApi {
  HttpAgentApi(this.baseUrl, this.token, {http.Client? client}) : _http = client ?? http.Client();

  final String baseUrl;
  final String token;
  final http.Client _http;
  http.Client? _stream;

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl/api/v1$path').replace(queryParameters: query);

  Map<String, String> get _headers => {'authorization': 'Bearer $token', 'content-type': 'application/json'};

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call, {Duration timeout = const Duration(seconds: 20)}) async {
    try {
      return _decode(await call().timeout(timeout));
    } on ApiException {
      rethrow;
    } catch (exc) {
      throw ApiException(null, '$exc');
    }
  }

  Future<Map<String, dynamic>> _get(String path, [Map<String, String>? query]) =>
      _send(() => _http.get(_uri(path, query), headers: _headers));

  // Uploads up to 20 MB take longer than a click.
  Future<Map<String, dynamic>> _post(String path, Object body) =>
      _send(() => _http.post(_uri(path), headers: _headers, body: jsonEncode(body)), timeout: const Duration(minutes: 2));

  List<Map<String, dynamic>> _list(Map<String, dynamic> body, String key) =>
      [for (final v in (body[key] as List? ?? const [])) v as Map<String, dynamic>];

  @override
  Future<AgentStatus> status() async => AgentStatus.fromJson(await _get('/status'));

  bool _summaries = true;

  // Summary rows are light (0.3.1); an older agent answers 400 to the view, and gets the full runs.
  @override
  Future<List<Run>> runs({int limit = 50, int? before}) async {
    final query = {'limit': '$limit', if (before != null) 'before': '$before'};
    if (_summaries) {
      try {
        return _list(await _get('/runs', {...query, 'view': 'summary'}), 'runs').map(Run.fromJson).toList();
      } on ApiException catch (exc) {
        if (exc.status != 400) rethrow;
        _summaries = false;
      }
    }
    return _list(await _get('/runs', query), 'runs').map(Run.fromJson).toList();
  }

  @override
  Future<Run> run(int id) async => Run.fromJson(await _get('/runs/$id'));

  @override
  Future<List<RunEvent>> runEvents(int id) async =>
      _list(await _get('/runs/$id/events'), 'events').map(RunEvent.fromJson).toList();

  @override
  Future<List<OwnerRequest>> requests({String status = 'open'}) async =>
      _list(await _get('/requests', {'status': status}), 'requests').map(OwnerRequest.fromJson).toList();

  @override
  Future<void> answer(int requestId, List<OwnerAnswer>? answers) async {
    await _post('/requests/$requestId/answer', {'answers': answers?.map((a) => a.toJson()).toList()});
  }

  bool _notifications = true;

  // Notifications are new in the core; an older agent answers 404, and the app simply shows none.
  @override
  Future<NotificationFeed> notifications({int limit = 50, int? before, int? runId}) async {
    if (!_notifications) return const NotificationFeed([], 0);
    try {
      final body = await _get('/notifications', {
        'limit': '$limit',
        if (before != null) 'before': '$before',
        if (runId != null) 'run_id': '$runId',
      });
      return NotificationFeed(
        _list(body, 'notifications').map(AppNotification.fromJson).toList(),
        (body['unread'] as num?)?.toInt() ?? 0,
      );
    } on ApiException catch (exc) {
      if (exc.status != 404) rethrow;
      _notifications = false;
      return const NotificationFeed([], 0);
    }
  }

  @override
  Future<AppNotification> readNotification(int id) async {
    final body = await _post('/notifications/$id/read', const {});
    return AppNotification.fromJson(Map<String, dynamic>.from(body['notification'] as Map));
  }

  @override
  Future<void> readAllNotifications() async {
    await _post('/notifications/read-all', const {});
  }

  @override
  Future<int> startRun(String prompt, {String workspace = 'app:tasks', List<Attachment> attachments = const []}) async {
    final body = await _post('/runs', {
      'workspace': workspace,
      'prompt': prompt,
      if (attachments.isNotEmpty) 'attachments': [for (final a in attachments) a.toJson()],
    });
    return (body['id'] as num).toInt();
  }

  @override
  Future<int> followUp(int runId, String prompt, {List<Attachment> attachments = const []}) async {
    final body = await _post('/runs/$runId/follow-up', {
      'prompt': prompt,
      if (attachments.isNotEmpty) 'attachments': [for (final a in attachments) a.toJson()],
    });
    return (body['id'] as num).toInt();
  }

  @override
  Future<void> cancelRun(int runId) async {
    await _post('/runs/$runId/cancel', const {});
  }

  @override
  Future<List<Workspace>> workspaces() async => _list(await _get('/workspaces'), 'workspaces').map(Workspace.fromJson).toList();

  @override
  Future<List<RecentFile>> recentFiles({int limit = 30, DateTime? before}) async => _list(
          await _get('/files/recent', {'limit': '$limit', if (before != null) 'before': before.toUtc().toIso8601String()}), 'files')
      .map(RecentFile.fromJson)
      .toList();

  @override
  Future<List<WorkspaceFile>> folder(int workspaceId, String path) async =>
      _list(await _get('/workspaces/$workspaceId/files', {if (path.isNotEmpty) 'path': path}), 'entries')
          .map(WorkspaceFile.fromJson)
          .toList();

  @override
  Future<List<int>> download(int workspaceId, String path) async {
    final encoded = path.split('/').map(Uri.encodeComponent).join('/');
    try {
      final res = await _http
          .get(Uri.parse('$baseUrl/api/v1/workspaces/$workspaceId/files/$encoded'), headers: {'authorization': 'Bearer $token'})
          .timeout(const Duration(minutes: 2));
      if (res.statusCode >= 400) _decode(res);
      return res.bodyBytes;
    } on ApiException {
      rethrow;
    } catch (exc) {
      throw ApiException(null, '$exc');
    }
  }

  @override
  Future<List<NamedItem>> skills() async => _list(await _get('/skills'), 'skills')
      .map((s) => NamedItem('${s['name']}', '${s['description'] ?? ''}'))
      .toList();

  @override
  Future<String> skill(String name) async => '${(await _get('/skills/${Uri.encodeComponent(name)}'))['content'] ?? ''}';

  @override
  Future<void> saveSkill(String name, String content) async {
    await _send(() => _http.put(_uri('/skills/${Uri.encodeComponent(name)}'), headers: _headers, body: jsonEncode({'content': content})));
  }

  @override
  Future<void> deleteSkill(String name) async {
    await _send(() => _http.delete(_uri('/skills/${Uri.encodeComponent(name)}'), headers: {'authorization': 'Bearer $token'}));
  }

  @override
  Future<List<Run>> searchRuns(String query, {int limit = 20}) async =>
      _list(await _get('/runs/search', {'q': query, 'limit': '$limit'}), 'runs').map(Run.fromJson).toList();

  @override
  Future<List<ModuleInfo>> modules() async => _list(await _get('/modules'), 'modules').map(ModuleInfo.fromJson).toList();

  @override
  Future<Object?> runAction(String module, String action, {Object? input}) async {
    final body = await _post('/modules/${Uri.encodeComponent(module)}/actions/${Uri.encodeComponent(action)}', {'input': ?input});
    return body['result'];
  }

  @override
  Future<List<ConfigSection>> configSchema() async => _list(await _get('/config/schema'), 'sections').map(ConfigSection.fromJson).toList();

  @override
  Future<Map<String, dynamic>> config() async {
    final body = await _get('/config');
    final values = body['config'];
    return values is Map ? Map<String, dynamic>.from(values) : const <String, dynamic>{};
  }

  @override
  Future<void> saveSection(String section, Object? value) async {
    await _send(() => _http.put(_uri('/config/${Uri.encodeComponent(section)}'), headers: _headers, body: jsonEncode({'value': value})));
  }

  @override
  Future<void> restart() async {
    await _post('/restart', const {});
  }

  @override
  Future<List<DeviceToken>> tokens() async => _list(await _get('/tokens'), 'tokens').map(DeviceToken.fromJson).toList();

  @override
  Future<void> changePassword({required String current, required String password}) async {
    await _send(() => _http.put(_uri('/owner/password'), headers: _headers,
        body: jsonEncode({'current_password': current, 'new_password': password})));
  }

  @override
  Future<void> revokeToken(int id) async {
    await _send(() => _http.delete(_uri('/tokens/$id'), headers: {'authorization': 'Bearer $token'}));
  }

  @override
  Future<List<String>> logs({int lines = 200}) async {
    final body = await _get('/logs', {'lines': '$lines'});
    return [for (final line in (body['lines'] as List? ?? const [])) '$line'];
  }

  @override
  Future<List<Consultation>> consultations({int limit = 50}) async =>
      _list(await _get('/consultations', {'limit': '$limit'}), 'consultations').map(Consultation.fromJson).toList();

  // Cancelling an open event stream closes its connection: waiting for the response to end would wait forever.
  @override
  Stream<ServerEvent> events() {
    _stream?.close();
    final client = _stream = http.Client();
    StreamSubscription<ServerEvent>? sub;
    var cancelled = false;
    late final StreamController<ServerEvent> out;
    void fail(Object exc) {
      if (cancelled || out.isClosed) return;
      out.addError(exc is ApiException ? exc : ApiException(null, '$exc'));
      out.close();
    }

    out = StreamController<ServerEvent>(
      onListen: () async {
        final request = http.Request('GET', _uri('/events'))..headers['authorization'] = 'Bearer $token';
        try {
          final res = await client.send(request);
          if (res.statusCode >= 400) throw ApiException(res.statusCode, 'events: ${res.reasonPhrase}');
          if (cancelled) return;
          sub = parseEventStream(res.stream).listen(out.add, onError: fail, onDone: () {
            if (!cancelled && !out.isClosed) out.close();
          });
        } catch (exc) {
          fail(exc);
        }
      },
      onCancel: () {
        cancelled = true;
        // The subscription first, then the connection: its "connection closed" goes nowhere.
        sub?.cancel().catchError((_) {});
        client.close();
        if (identical(_stream, client)) _stream = null;
      },
    );
    return out.stream;
  }

  @override
  void close() {
    _stream?.close();
    _http.close();
  }
}
