// What the Famulus client API (/api/v1) returns, as the app reads it.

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
  });

  factory Run.fromJson(Map<String, dynamic> j) {
    final ws = j['workspace'] is Map ? j['workspace'] as Map : const {};
    return Run(
      id: (j['id'] as num).toInt(),
      status: _runStatus(_str(j['status'])),
      origin: _str(j['origin']),
      title: j['title'] as String?,
      prompt: _str(j['prompt']),
      answer: _str(j['answer']),
      error: j['error'] as String?,
      workspaceName: _str(ws['name']).isEmpty ? _str(ws['key']) : _str(ws['name']),
      createdAt: _date(j['createdAt']) ?? DateTime.now(),
      finishedAt: _date(j['finishedAt']),
      parentRunId: (j['parentRunId'] as num?)?.toInt(),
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
