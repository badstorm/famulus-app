// An agent is one Famulus agent on one server. Its session keeps what the app shows of it current: the status, the
// runs, the open requests, refreshed on the agent's live events.
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api/client.dart';
import '../api/models.dart';

class Agent {
  const Agent({required this.id, required this.url, required this.name, this.owner, this.tokenId});

  factory Agent.fromJson(Map<String, dynamic> j) => Agent(
        id: '${j['id']}',
        url: '${j['url']}',
        name: '${j['name'] ?? 'Famulus'}',
        owner: j['owner'] as String?,
        tokenId: (j['tokenId'] as num?)?.toInt(),
      );

  /// The instance id: the agent's public key.
  final String id;
  final String url;
  final String name;
  final String? owner;

  /// The id of this app's device token on the agent, to revoke it when the agent is removed.
  final int? tokenId;

  /// The host, for the agent menu.
  String get host => Uri.tryParse(url)?.authority ?? url;

  Agent copyWith({String? name, String? owner}) =>
      Agent(id: id, url: url, name: name ?? this.name, owner: owner ?? this.owner, tokenId: tokenId);

  Map<String, dynamic> toJson() => {'id': id, 'url': url, 'name': name, 'owner': owner, 'tokenId': tokenId};
}

enum Connection { connecting, online, offline }

class AgentSession extends ChangeNotifier {
  AgentSession(this.agent, this.api, {this.retryMax = const Duration(seconds: 30)});

  Agent agent;
  final AgentApi api;
  final Duration retryMax;

  Connection connection = Connection.connecting;
  AgentStatus? status;
  List<Run> runs = const [];
  List<OwnerRequest> requests = const [];
  String? error;

  /// The agent's name and owner changed on the agent (the identity section): the app saves them.
  void Function(Agent agent)? onIdentity;

  StreamSubscription<dynamic>? _events;
  Timer? _retry;
  Timer? _refreshSoon;
  int _failures = 0;
  bool _disposed = false;

  int get pendingCount => requests.where((r) => r.open).length;

  List<Run> get activeRuns => runs.where((r) => r.status == RunStatus.queued || r.status == RunStatus.running).toList();

  List<Run> get finishedRuns => runs.where((r) => !(r.status == RunStatus.queued || r.status == RunStatus.running)).toList();

  /// Loads everything, then follows the live events.
  Future<void> start() async {
    await refresh();
    _listen();
  }

  Future<void> refresh() async {
    try {
      final results = await Future.wait([api.status(), api.runs(limit: 50), api.requests()]);
      if (_disposed) return;
      status = results[0] as AgentStatus;
      runs = results[1] as List<Run>;
      requests = results[2] as List<OwnerRequest>;
      connection = Connection.online;
      error = null;
      _failures = 0;
      final s = status!;
      if (s.name != agent.name || s.owner != agent.owner) {
        agent = agent.copyWith(name: s.name, owner: s.owner);
        onIdentity?.call(agent);
      }
    } on ApiException catch (exc) {
      if (_disposed) return;
      connection = Connection.offline;
      error = exc.message;
    }
    if (!_disposed) notifyListeners();
  }

  void _listen() {
    if (_disposed) return;
    _events?.cancel();
    _events = api.events().listen(
      (event) {
        _failures = 0;
        if (event.name == 'run.text' || event.name == 'run.tool') return;
        _refreshSoon?.cancel();
        _refreshSoon = Timer(const Duration(milliseconds: 300), refresh);
      },
      onError: (_) => _reconnect(),
      onDone: _reconnect,
      cancelOnError: true,
    );
  }

  void _reconnect() {
    if (_disposed) return;
    _failures++;
    if (_failures > 1 && connection != Connection.offline) {
      connection = Connection.offline;
      notifyListeners();
    }
    final seconds = min(retryMax.inSeconds, 1 << min(_failures, 5));
    _retry?.cancel();
    _retry = Timer(Duration(seconds: max(1, seconds)), () async {
      await refresh();
      _listen();
    });
  }

  Future<void> answer(OwnerRequest request, List<OwnerAnswer>? answers) async {
    await api.answer(request.id, answers);
    requests = [for (final r in requests) if (r.id != request.id) r];
    notifyListeners();
    await refresh();
  }

  Future<int> startTask(String prompt) async {
    final id = await api.startRun(prompt);
    await refresh();
    return id;
  }

  @override
  void dispose() {
    _disposed = true;
    _events?.cancel();
    _retry?.cancel();
    _refreshSoon?.cancel();
    api.close();
    super.dispose();
  }
}
