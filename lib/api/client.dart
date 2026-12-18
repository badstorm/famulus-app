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
  Future<List<Run>> runs({int limit = 50});
  Future<Run> run(int id);
  Future<List<RunEvent>> runEvents(int id);
  Future<List<OwnerRequest>> requests({String status = 'open'});
  Future<void> answer(int requestId, List<OwnerAnswer>? answers);
  Future<int> startRun(String prompt, {String workspace = 'app:tasks'});
  Future<List<NamedItem>> workspaces();
  Future<List<NamedItem>> skills();
  Future<void> revokeToken(int id);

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
    final message = body is Map && body['error'] != null ? '${body['error']}' : res.reasonPhrase ?? 'error';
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

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call) async {
    try {
      return _decode(await call().timeout(const Duration(seconds: 20)));
    } on ApiException {
      rethrow;
    } catch (exc) {
      throw ApiException(null, '$exc');
    }
  }

  Future<Map<String, dynamic>> _get(String path, [Map<String, String>? query]) =>
      _send(() => _http.get(_uri(path, query), headers: _headers));

  Future<Map<String, dynamic>> _post(String path, Object body) =>
      _send(() => _http.post(_uri(path), headers: _headers, body: jsonEncode(body)));

  List<Map<String, dynamic>> _list(Map<String, dynamic> body, String key) =>
      [for (final v in (body[key] as List? ?? const [])) v as Map<String, dynamic>];

  @override
  Future<AgentStatus> status() async => AgentStatus.fromJson(await _get('/status'));

  @override
  Future<List<Run>> runs({int limit = 50}) async =>
      _list(await _get('/runs', {'limit': '$limit'}), 'runs').map(Run.fromJson).toList();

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

  @override
  Future<int> startRun(String prompt, {String workspace = 'app:tasks'}) async {
    final body = await _post('/runs', {'workspace': workspace, 'prompt': prompt});
    return (body['id'] as num).toInt();
  }

  @override
  Future<List<NamedItem>> workspaces() async => _list(await _get('/workspaces'), 'workspaces')
      .map((w) => NamedItem('${w['name'] ?? w['key']}', '${w['key'] ?? ''}'))
      .toList();

  @override
  Future<List<NamedItem>> skills() async => _list(await _get('/skills'), 'skills')
      .map((s) => NamedItem('${s['name']}', '${s['description'] ?? ''}'))
      .toList();

  @override
  Future<void> revokeToken(int id) async {
    await _send(() => _http.delete(_uri('/tokens/$id'), headers: {'authorization': 'Bearer $token'}));
  }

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
