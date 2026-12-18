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

/// What a running run is doing now, from the live events: the text it writes and the tools it calls.
class LiveRun extends ChangeNotifier {
  String text = '';
  final List<String> tools = [];

  void _add(String delta) {
    text += delta;
    notifyListeners();
  }

  void _tool(String name) {
    tools.add(name);
    notifyListeners();
  }
}

class AgentSession extends ChangeNotifier {
  AgentSession(this.agent, this.api, {this.retryMax = const Duration(seconds: 30)});

  Agent agent;
  final AgentApi api;
  final Duration retryMax;

  Connection connection = Connection.connecting;
  AgentStatus? status;
  List<Run> runs = const [];
  List<OwnerRequest> requests = const [];
  List<AppNotification> notifications = const [];
  int unread = 0;
  String? error;

  /// The agent's name and owner changed on the agent (the identity section): the app saves them.
  void Function(Agent agent)? onIdentity;

  /// A live event, as it comes: for notifications.
  void Function(AgentSession session, String name, Map<String, dynamic> data)? onEvent;

  /// A config section was saved: it applies after a restart of the agent.
  bool restartPending = false;

  /// Older runs are loaded on request (the activity's "more"); false once the first run is reached.
  bool hasOlder = true;

  final Map<int, LiveRun> _live = {};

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
      // As many runs as are shown, so a refresh does not drop the older pages.
      final results = await Future.wait([
        api.status(),
        api.runs(limit: max(50, min(runs.length, 500))),
        api.requests(),
        api.notifications(),
      ]);
      if (_disposed) return;
      status = results[0] as AgentStatus;
      runs = results[1] as List<Run>;
      requests = results[2] as List<OwnerRequest>;
      final feed = results[3] as NotificationFeed;
      notifications = feed.items;
      unread = feed.unread;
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
        final data = event.json ?? const <String, dynamic>{};
        onEvent?.call(this, event.name, data);
        if (event.name == 'notification' && data['notification'] is Map) {
          final n = AppNotification.fromJson(Map<String, dynamic>.from(data['notification'] as Map));
          final known = notifications.any((x) => x.id == n.id);
          notifications = [n, ...notifications.where((x) => x.id != n.id)];
          if (!known && n.unread) unread++;
          notifyListeners();
          return;
        }
        final runId = (data['runId'] as num?)?.toInt();
        if (event.name == 'run.text' && runId != null) {
          live(runId)._add('${data['delta'] ?? ''}');
          return;
        }
        if (event.name == 'run.tool') {
          if (runId != null && data['phase'] == 'start') live(runId)._tool('${data['name'] ?? ''}');
          return;
        }
        if (event.name == 'run.finished' && data['run'] is Map) _live.remove(((data['run'] as Map)['id'] as num?)?.toInt())?.dispose();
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

  Future<void> markRead(AppNotification notification) async {
    if (!notification.unread) return;
    final updated = await api.readNotification(notification.id);
    notifications = [for (final n in notifications) n.id == updated.id ? updated : n];
    unread = max(0, unread - 1);
    notifyListeners();
  }

  Future<void> markAllRead() async {
    await api.readAllNotifications();
    final now = DateTime.now();
    notifications = [for (final n in notifications) n.unread ? n.copyWith(readAt: now) : n];
    unread = 0;
    notifyListeners();
  }

  /// What a run does now; empty until its live events come.
  LiveRun live(int runId) => _live.putIfAbsent(runId, LiveRun.new);

  Future<int> startTask(String prompt, {List<Attachment> attachments = const []}) async {
    final id = await api.startRun(prompt, attachments: attachments);
    await refresh();
    return id;
  }

  Future<int> followUp(int runId, String prompt, {List<Attachment> attachments = const []}) async {
    final id = await api.followUp(runId, prompt, attachments: attachments);
    await refresh();
    return id;
  }

  Future<void> cancel(int runId) async {
    await api.cancelRun(runId);
    await refresh();
  }

  Future<void> saveSection(String section, Object? value) async {
    await api.saveSection(section, value);
    restartPending = true;
    notifyListeners();
  }

  /// The agent restarts after answering; its events drop and the session reconnects.
  Future<void> restart() async {
    await api.restart();
    restartPending = false;
    connection = Connection.connecting;
    notifyListeners();
  }

  /// The next page of older runs.
  Future<void> loadOlder() async {
    if (runs.isEmpty) return;
    final older = await api.runs(limit: 50, before: runs.last.id);
    if (_disposed) return;
    hasOlder = older.length == 50;
    runs = [...runs, ...older];
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _events?.cancel();
    _retry?.cancel();
    _refreshSoon?.cancel();
    for (final l in _live.values) {
      l.dispose();
    }
    api.close();
    super.dispose();
  }
}
