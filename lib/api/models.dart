// What the Famulus client API (/api/v1) returns, as the app reads it.
import 'dart:convert';

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
String _str(Object? v) => v == null ? '' : '$v';

class ModuleHealth {
  const ModuleHealth({required this.name, required this.state, this.message});

  factory ModuleHealth.fromJson(Map<String, dynamic> j) {
    final h = j['health'] is Map ? j['health'] as Map : const {};
    return ModuleHealth(name: _str(j['name']), state: _str(h['state']), message: h['message'] as String?);
  }

  final String name;

  /// ok, off, error or unknown.
  final String state;
  final String? message;

  bool get answering => state == 'ok';
}

class AgentStatus {
  const AgentStatus({
    required this.version,
    required this.instanceId,
    required this.name,
    required this.owner,
    required this.model,
    required this.modules,
    required this.openRequests,
  });

  factory AgentStatus.fromJson(Map<String, dynamic> j) {
    final instance = j['instance'] is Map ? j['instance'] as Map : const {};
    return AgentStatus(
      version: _str(j['version']),
      instanceId: _str(instance['id']),
      name: _str(instance['name']).isEmpty ? 'Famulus' : _str(instance['name']),
      owner: instance['owner'] as String?,
      model: j['model'] as String?,
      modules: [for (final m in (j['modules'] as List? ?? const [])) ModuleHealth.fromJson(m as Map<String, dynamic>)],
      openRequests: (j['openRequests'] as num?)?.toInt() ?? 0,
    );
  }

  final String version;

  /// The instance's public key: what identifies an agent.
  final String instanceId;
  final String name;
  final String? owner;
  final String? model;
  final List<ModuleHealth> modules;
  final int openRequests;

  /// The modules that are on, not the database and other core parts that are always there.
  Iterable<ModuleHealth> get activeModules => modules.where((m) => m.state != 'off' && m.state != 'unknown');

  Iterable<ModuleHealth> get problems => modules.where((m) => m.state == 'error');
}

enum RunStatus { queued, running, waitingOwner, done, error, interrupted }

RunStatus _runStatus(String s) => switch (s) {
      'queued' => RunStatus.queued,
      'running' => RunStatus.running,
      'waiting_owner' => RunStatus.waitingOwner,
      'error' => RunStatus.error,
      'interrupted' => RunStatus.interrupted,
      _ => RunStatus.done,
    };

class Run {
  const Run({
    required this.id,
    required this.status,
    required this.origin,
    required this.title,
    required this.prompt,
    required this.answer,
    required this.workspaceName,
    required this.createdAt,
    this.error,
    this.finishedAt,
    this.parentRunId,
    this.workspaceId,
    this.label,
    this.writtenCount = 0,
    this.written = const [],
    this.children = const [],
    this.decision,
  });

  /// A run as `GET /runs/{id}` gives it, or a summary row (`view=summary`, and the live events): the summary has the
  /// start of the request where the run has the prompt, and counts the files it wrote where the run lists them.
  factory Run.fromJson(Map<String, dynamic> j) {
    final ws = j['workspace'] is Map ? j['workspace'] as Map : const {};
    final written = j['written'] is List
        ? [for (final f in j['written'] as List) WorkspaceFile.fromJson(f as Map<String, dynamic>)].where((f) => !f.isLog).toList()
        : const <WorkspaceFile>[];
    return Run(
      id: (j['id'] as num).toInt(),
      status: _runStatus(_str(j['status'])),
      origin: _str(j['origin']),
      label: j['originLabel'] as String?,
      title: j['title'] as String?,
      prompt: _str(j['prompt'] ?? j['request']),
      answer: _str(j['answer']),
      error: j['error'] as String?,
      workspaceName: _str(ws['name']).isEmpty ? _str(ws['key']) : _str(ws['name']),
      workspaceId: (ws['id'] as num?)?.toInt(),
      createdAt: _date(j['createdAt']) ?? DateTime.now(),
      finishedAt: _date(j['finishedAt']),
      parentRunId: (j['parentRunId'] as num?)?.toInt(),
      writtenCount: j['written'] is num ? (j['written'] as num).toInt() : written.length,
      written: written,
      children: [
        for (final c in (j['children'] as List? ?? const []))
          (id: ((c as Map)['id'] as num).toInt(), status: _runStatus(_str(c['status'])), createdAt: _date(c['createdAt']) ?? DateTime.now()),
      ],
      decision: j['decision'] is Map ? Decision.fromJson(Map<String, dynamic>.from(j['decision'] as Map)) : null,
    );
  }

  final int id;
  final RunStatus status;

  /// The module that started it (email_assistant, chat, api…).
  final String origin;
  final String? title;
  final String prompt;
  final String answer;
  final String? error;
  final String workspaceName;
  final DateTime createdAt;
  final DateTime? finishedAt;
  final int? parentRunId;
  final int? workspaceId;

  /// The origin as the agent names it (its module's section title); null from an agent before 0.3.1.
  final String? label;

  /// How many files it wrote; [written] lists them on the run's own page.
  final int writtenCount;
  final List<WorkspaceFile> written;

  /// The files worth showing to the owner: log files are scratch output, not results.
  List<WorkspaceFile> get visibleWritten => [for (final f in written) if (!f.isLog) f];

  /// The runs that continue it: follow-ups, answers after a restart.
  final List<({int id, RunStatus status, DateTime createdAt})> children;

  /// Its latest decided approval (summary rows only).
  final Decision? decision;

  /// A follow-up waits for the run to finish.
  bool get finished => status == RunStatus.done || status == RunStatus.error || status == RunStatus.interrupted;

  bool get cancellable => status == RunStatus.queued || status == RunStatus.running;

  /// The origin as the app shows it.
  String get originName => (label ?? '').isNotEmpty ? label! : originLabel(origin);

  bool get active => status == RunStatus.queued || status == RunStatus.running || status == RunStatus.waitingOwner;

  /// A one-line title: the run's own, else the start of the request.
  String get headline {
    final t = (title ?? '').trim();
    return t.isNotEmpty ? t : opening(prompt);
  }
}

/// The start of a text on one line (as the core's history does).
String opening(String text, [int max = 120]) {
  final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return line.length <= max ? line : '${line.substring(0, max - 1).trimRight()}…';
}

/// A readable name for a run's origin: the module, or the app.
String originLabel(String origin) {
  final o = origin.toLowerCase();
  if (o.contains('mail') || o == 'imap') return 'Email';
  if (o == 'chat' || o.contains('talk') || o.contains('telegram')) return 'Chat';
  if (o.contains('odoo')) return 'Odoo';
  if (o == 'api') return 'App';
  return o.isEmpty ? '—' : '${o[0].toUpperCase()}${o.substring(1)}';
}

class QuestionOption {
  const QuestionOption({required this.value, required this.label, this.detail});

  factory QuestionOption.fromJson(Map<String, dynamic> j) =>
      QuestionOption(value: _str(j['value']), label: _str(j['label']), detail: j['detail'] as String?);

  final String value;
  final String label;
  final String? detail;
}

class OwnerQuestion {
  const OwnerQuestion({required this.id, required this.question, required this.options, this.detail, this.multiple = false});

  factory OwnerQuestion.fromJson(Map<String, dynamic> j) => OwnerQuestion(
        id: _str(j['id']),
        question: _str(j['question']),
        detail: j['detail'] as String?,
        multiple: j['multiple'] == true,
        options: [for (final o in (j['options'] as List? ?? const [])) QuestionOption.fromJson(o as Map<String, dynamic>)],
      );

  final String id;
  final String question;
  final String? detail;
  final List<QuestionOption> options;
  final bool multiple;
}

/// A question the agent asks, or an approval a module asks before acting.
class OwnerRequest {
  const OwnerRequest({
    required this.id,
    required this.approval,
    required this.status,
    required this.message,
    required this.questions,
    required this.runId,
    required this.origin,
    required this.createdAt,
  });

  factory OwnerRequest.fromJson(Map<String, dynamic> j) {
    final run = j['run'] is Map ? j['run'] as Map : const {};
    return OwnerRequest(
      id: (j['id'] as num).toInt(),
      approval: j['kind'] == 'approval',
      status: _str(j['status']),
      message: _str(j['message']),
      questions: [for (final q in (j['questions'] as List? ?? const [])) OwnerQuestion.fromJson(q as Map<String, dynamic>)],
      runId: (run['id'] as num?)?.toInt() ?? 0,
      origin: _str(run['origin']),
      createdAt: _date(j['createdAt']) ?? DateTime.now(),
    );
  }

  final int id;
  final bool approval;

  /// open, answered, skipped, expired or cancelled.
  final String status;
  final String message;
  final List<OwnerQuestion> questions;
  final int runId;
  final String origin;
  final DateTime createdAt;

  bool get open => status == 'open';
}

/// An update for the owner, from a module or the agent's notify_owner tool (`GET /notifications`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.text,
    required this.source,
    required this.createdAt,
    this.runId,
    this.readAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: (j['id'] as num).toInt(),
        text: _str(j['text']),
        source: _str(j['source']),
        runId: (j['runId'] as num?)?.toInt(),
        createdAt: _date(j['createdAt']) ?? DateTime.now(),
        readAt: _date(j['readAt']),
      );

  final int id;
  final String text;

  /// A module's name, or "agent" for the agent's tool.
  final String source;

  /// The run it comes from, when there is one.
  final int? runId;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get unread => readAt == null;

  AppNotification copyWith({DateTime? readAt}) => AppNotification(
        id: id,
        text: text,
        source: source,
        runId: runId,
        createdAt: createdAt,
        readAt: readAt ?? this.readAt,
      );
}

/// The latest notifications and how many are unread on the agent.
class NotificationFeed {
  const NotificationFeed(this.items, this.unread);

  final List<AppNotification> items;
  final int unread;
}

/// A device token of the agent (`GET /tokens`).
class DeviceToken {
  const DeviceToken({required this.id, required this.device, required this.createdAt, this.lastUsedAt, this.revokedAt});

  factory DeviceToken.fromJson(Map<String, dynamic> j) => DeviceToken(
        id: (j['id'] as num).toInt(),
        device: _str(j['device']),
        createdAt: _date(j['createdAt']) ?? DateTime.now(),
        lastUsedAt: _date(j['lastUsedAt']),
        revokedAt: _date(j['revokedAt']),
      );

  final int id;
  final String device;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;

  bool get active => revokedAt == null;

  DeviceToken copyWith({DateTime? revokedAt}) =>
      DeviceToken(id: id, device: device, createdAt: createdAt, lastUsedAt: lastUsedAt, revokedAt: revokedAt ?? this.revokedAt);
}

/// One cloud consultation, allowed or refused (`GET /consultations`).
class Consultation {
  const Consultation({
    required this.id,
    required this.createdAt,
    required this.source,
    required this.status,
    required this.question,
    this.session,
    this.reasons,
    this.answer,
    this.model,
  });

  factory Consultation.fromJson(Map<String, dynamic> j) => Consultation(
        id: (j['id'] as num?)?.toInt() ?? 0,
        createdAt: _date(j['createdAt']) ?? DateTime.now(),
        source: _str(j['source']),
        session: j['session'] as String?,
        status: _str(j['status']),
        question: _str(j['question']),
        reasons: j['reasons'] == null ? null : '${j['reasons']}',
        answer: j['answer'] as String?,
        model: j['model'] as String?,
      );

  final int id;
  final DateTime createdAt;

  /// tool (asked by the agent) or escalation (the session stalled).
  final String source;
  final String? session;

  /// answered, blocked, limited, paused or error.
  final String status;
  final String question;
  final String? reasons;
  final String? answer;
  final String? model;
}

/// An answer to one question: the chosen option values and free text.
class OwnerAnswer {
  const OwnerAnswer({required this.id, this.values = const [], this.text});

  final String id;
  final List<String> values;
  final String? text;

  Map<String, dynamic> toJson() => {'id': id, 'values': values, if (text != null && text!.trim().isNotEmpty) 'text': text!.trim()};
}

/// One entry of a run's history (`GET /runs/{id}/events`).
class RunEvent {
  const RunEvent({required this.at, required this.type, required this.data});

  factory RunEvent.fromJson(Map<String, dynamic> j) =>
      RunEvent(at: _date(j['at']) ?? DateTime.now(), type: _str(j['type']), data: j['data'] is Map ? Map<String, dynamic>.from(j['data'] as Map) : const {});

  final DateTime at;
  final String type;
  final Map<String, dynamic> data;
}

class NamedItem {
  const NamedItem(this.name, this.description);

  final String name;
  final String description;
}

/// An approval of a run, decided.
class Decision {
  const Decision({required this.action, required this.approved, required this.status, this.note, this.at});

  factory Decision.fromJson(Map<String, dynamic> j) => Decision(
        action: _str(j['action']),
        approved: j['approved'] == true,
        status: _str(j['status']),
        note: j['note'] as String?,
        at: _date(j['at']),
      );

  final String action;
  final bool approved;

  /// answered, skipped, expired or cancelled.
  final String status;
  final String? note;
  final DateTime? at;
}

/// A workspace: one folder of the agent, per contact or topic.
class Workspace {
  const Workspace({required this.id, required this.key, required this.name});

  factory Workspace.fromJson(Map<String, dynamic> j) =>
      Workspace(id: (j['id'] as num?)?.toInt() ?? 0, key: _str(j['key']), name: _str(j['name']).isEmpty ? _str(j['key']) : _str(j['name']));

  final int id;

  /// Chosen by the module, e.g. email:<address>.
  final String key;
  final String name;
}

/// A file or a folder in a workspace.
class WorkspaceFile {
  const WorkspaceFile({required this.path, required this.name, required this.size, this.modifiedAt, this.dir = false});

  factory WorkspaceFile.fromJson(Map<String, dynamic> j) => WorkspaceFile(
        path: _str(j['path']),
        name: _str(j['name']).isEmpty ? _str(j['path']).split('/').last : _str(j['name']),
        size: (j['size'] as num?)?.toInt() ?? 0,
        modifiedAt: _date(j['modifiedAt']),
        dir: j['type'] == 'dir',
      );

  /// Relative to the workspace.
  final String path;
  final String name;
  final int size;
  final DateTime? modifiedAt;
  final bool dir;

  /// The folder it is in, relative to the workspace ('' at the top).
  String get folder => path.contains('/') ? path.substring(0, path.lastIndexOf('/')) : '';

  /// A log is scratch output the agent leaves behind, not something to show the owner.
  bool get isLog => !dir && path.toLowerCase().endsWith('.log');
}

/// A file a run wrote, with its run and workspace (`GET /files/recent`).
class RecentFile {
  const RecentFile({required this.file, required this.runId, required this.runTitle, required this.workspace});

  factory RecentFile.fromJson(Map<String, dynamic> j) {
    final run = j['run'] is Map ? j['run'] as Map : const {};
    return RecentFile(
      file: WorkspaceFile.fromJson(j),
      runId: (run['id'] as num?)?.toInt() ?? 0,
      runTitle: _str(run['title']),
      workspace: Workspace.fromJson(j['workspace'] is Map ? Map<String, dynamic>.from(j['workspace'] as Map) : const {}),
    );
  }

  final WorkspaceFile file;
  final int runId;
  final String runTitle;
  final Workspace workspace;
}

/// A file sent with a task or a follow-up.
class Attachment {
  const Attachment({required this.name, required this.bytes, this.mimeType});

  final String name;
  final List<int> bytes;
  final String? mimeType;

  Map<String, dynamic> toJson() => {'name': name, 'data': base64Encode(bytes), 'mimeType': ?mimeType};
}

/// A size as people read it: 820 B, 14 KB, 3.2 MB.
String sizeLabel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// A module of the agent (`GET /modules`).
class ModuleInfo {
  const ModuleInfo({required this.name, required this.description, required this.loaded, required this.health, this.configSection, this.actions = const []});

  factory ModuleInfo.fromJson(Map<String, dynamic> j) => ModuleInfo(
        name: _str(j['name']),
        description: _str(j['description']),
        loaded: j['loaded'] != false,
        health: ModuleHealth.fromJson(j),
        configSection: j['configSection'] as String?,
        actions: [for (final a in (j['actions'] as List? ?? const [])) ModuleAction.fromJson(a as Map<String, dynamic>)],
      );

  final String name;
  final String description;

  /// False: installed but off, until its config section is set.
  final bool loaded;
  final ModuleHealth health;
  final String? configSection;
  final List<ModuleAction> actions;

  /// Part of the core itself (the database), not a module the owner installs and configures.
  bool get core => name == 'database';
}

class ModuleAction {
  const ModuleAction({required this.name, required this.title, this.description, this.input});

  factory ModuleAction.fromJson(Map<String, dynamic> j) => ModuleAction(
        name: _str(j['name']),
        title: _str(j['title']).isEmpty ? _str(j['name']) : _str(j['title']),
        description: j['description'] as String?,
        input: j['input'] is Map ? Map<String, dynamic>.from(j['input'] as Map) : null,
      );

  final String name;
  final String title;
  final String? description;

  /// JSON Schema of its input; null when it takes none.
  final Map<String, dynamic>? input;
}

/// A section of the config file with its JSON Schema (`GET /config/schema`).
class ConfigSection {
  const ConfigSection({required this.section, required this.title, required this.schema, this.description, this.module});

  factory ConfigSection.fromJson(Map<String, dynamic> j) => ConfigSection(
        section: _str(j['section']),
        title: _str(j['title']).isEmpty ? _str(j['section']) : _str(j['title']),
        description: j['description'] as String?,
        module: j['module'] as String?,
        schema: j['schema'] is Map ? Map<String, dynamic>.from(j['schema'] as Map) : const {},
      );

  /// The top-level key of the config file.
  final String section;
  final String title;
  final String? description;

  /// The module that declares it; null for the core's.
  final String? module;
  final Map<String, dynamic> schema;
}
