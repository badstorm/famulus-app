// The app's state: its settings, the connected agent, the one in view and the page shown.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../api/client.dart';
import 'agent.dart';
import 'storage.dart';

enum AppPage { home, activity, files, workspaces, skills, settings, run }

/// Why an agent could not be added.
enum AddAgentError { wrongPassword, defaultPassword, unreachable, alreadyAdded, tooMany, other }

class AddAgentFailure implements Exception {
  const AddAgentFailure(this.reason, [this.detail = '']);

  final AddAgentError reason;

  /// The agent's name (already added) or its message (other).
  final String detail;
}

class AppSettings {
  const AppSettings({this.language = 'system', this.theme = 'system'});

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        language: const ['system', 'en', 'it'].contains(j['language']) ? j['language'] as String : 'system',
        theme: const ['system', 'dark', 'light'].contains(j['theme']) ? j['theme'] as String : 'system',
      );

  /// system, en or it.
  final String language;

  /// system, dark or light.
  final String theme;

  Locale? get locale => language == 'system' ? null : Locale(language);

  ThemeMode get themeMode => switch (theme) { 'dark' => ThemeMode.dark, 'light' => ThemeMode.light, _ => ThemeMode.system };

  Map<String, dynamic> toJson() => {'language': language, 'theme': theme};
}

class AppState extends ChangeNotifier {
  AppState({required this.storage, required this.secrets, required this.connector, String? deviceName})
      : deviceName = deviceName ?? _defaultDevice();

  final AppStorage storage;
  final SecretStore secrets;
  final AgentConnector connector;
  final String deviceName;

  AppSettings settings = const AppSettings();
  final List<AgentSession> sessions = [];
  String? currentId;
  AppPage page = AppPage.home;
  AppPage _from = AppPage.home;
  int? runId;
  bool loaded = false;

  /// What the top bar searches for: the activity shows the runs that match it.
  String query = '';

  static String _defaultDevice() {
    try {
      return 'Famulus app on ${Platform.localHostname}';
    } catch (_) {
      return 'Famulus app';
    }
  }

  static String _tokenKey(String id) => 'famulus.agent.$id.token';

  AgentSession? get current {
    for (final s in sessions) {
      if (s.agent.id == currentId) return s;
    }
    return sessions.isEmpty ? null : sessions.first;
  }

  /// Open requests in the agent not in view.
  int get pendingElsewhere => sessions.where((s) => s != current).fold(0, (n, s) => n + s.pendingCount);

  /// The page the sidebar shows as selected: a run's page belongs to the one it was opened from.
  AppPage get section => page == AppPage.run ? _from : page;

  Future<void> load() async {
    settings = AppSettings.fromJson(await storage.read('settings'));
    final saved = await storage.read('agents');
    for (final d in (saved['agents'] as List? ?? const [])) {
      final agent = Agent.fromJson(d as Map<String, dynamic>);
      final token = await secrets.read(_tokenKey(agent.id));
      if (token == null) continue;
      _attach(agent, token);
    }
    currentId = saved['current'] as String? ?? (sessions.isEmpty ? null : sessions.first.agent.id);
    loaded = true;
    notifyListeners();
  }

  AgentSession _attach(Agent agent, String token) {
    final session = AgentSession(agent, connector.open(agent.url, token));
    session.onIdentity = (_) => _saveAgents();
    session.addListener(notifyListeners);
    sessions.add(session);
    session.start();
    return session;
  }

  Future<void> _saveAgents() => storage.write('agents', {
        'current': currentId,
        'agents': [for (final s in sessions) s.agent.toJson()],
      });

  Future<void> setSettings(AppSettings value) async {
    settings = value;
    notifyListeners();
    await storage.write('settings', value.toJson());
  }

  /// Connects an agent with its owner's password and makes it the current one.
  Future<Agent> addAgent(String url, String password) async {
    final base = normalizeBaseUrl(url);
    if (base.isEmpty || Uri.tryParse(base)?.host.isEmpty != false) throw const AddAgentFailure(AddAgentError.unreachable);
    final TokenGrant grant;
    try {
      grant = await connector.requestToken(base, password, deviceName);
    } on ApiException catch (exc) {
      throw AddAgentFailure(switch (exc.status) {
        null => AddAgentError.unreachable,
        401 => AddAgentError.wrongPassword,
        403 => AddAgentError.defaultPassword,
        404 => AddAgentError.unreachable,
        429 => AddAgentError.tooMany,
        _ => AddAgentError.other,
      }, exc.message);
    }
    final api = connector.open(base, grant.token);
    try {
      final status = await api.status();
      for (final s in sessions) {
        if (s.agent.id == status.instanceId) {
          await _revokeQuietly(api, grant.id);
          throw AddAgentFailure(AddAgentError.alreadyAdded, s.agent.name);
        }
      }
      final agent = Agent(id: status.instanceId, url: base, name: status.name, owner: status.owner, tokenId: grant.id);
      await secrets.write(_tokenKey(agent.id), grant.token);
      _attach(agent, grant.token);
      currentId = agent.id;
      page = AppPage.home;
      await _saveAgents();
      notifyListeners();
      return agent;
    } on ApiException catch (exc) {
      throw AddAgentFailure(exc.status == null ? AddAgentError.unreachable : AddAgentError.other, exc.message);
    } finally {
      api.close();
    }
  }

  Future<void> _revokeQuietly(AgentApi api, int tokenId) async {
    try {
      await api.revokeToken(tokenId);
    } catch (_) {}
  }

  /// Forgets an agent, and revokes this computer's token on the agent when it answers.
  Future<void> removeAgent(String id) async {
    final session = sessions.where((s) => s.agent.id == id).firstOrNull;
    if (session == null) return;
    if (session.agent.tokenId != null) await _revokeQuietly(session.api, session.agent.tokenId!);
    sessions.remove(session);
    session.removeListener(notifyListeners);
    session.dispose();
    await secrets.delete(_tokenKey(id));
    if (currentId == id) currentId = sessions.isEmpty ? null : sessions.first.agent.id;
    await _saveAgents();
    notifyListeners();
  }

  void select(String id) {
    if (currentId == id) return;
    currentId = id;
    page = AppPage.home;
    runId = null;
    _saveAgents();
    notifyListeners();
  }

  void go(AppPage to) {
    page = to;
    runId = null;
    query = '';
    notifyListeners();
  }

  /// Searches the runs of the agent in view: the activity, filtered.
  void search(String text) {
    page = AppPage.activity;
    runId = null;
    query = text.trim();
    notifyListeners();
  }

  void openRun(int id) {
    if (page != AppPage.run) _from = page;
    page = AppPage.run;
    runId = id;
    notifyListeners();
  }

  void back() {
    page = _from;
    runId = null;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in sessions) {
      s.dispose();
    }
    super.dispose();
  }
}
