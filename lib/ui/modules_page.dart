// The external modules of the agent in view: one tab per module, with its status, actions and configuration form.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';
import 'schema_form.dart';

class ModulesPage extends StatefulWidget {
  const ModulesPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<ModulesPage> createState() => _ModulesPageState();
}

class _ModulesPageState extends State<ModulesPage> with TickerProviderStateMixin {
  List<ModuleInfo>? _modules;
  List<ConfigSection>? _sections;
  Map<String, dynamic>? _config;
  String? _error;
  bool _loading = true;
  TabController? _tabs;
  bool restarting = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _tabs?.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = widget.session.api;
      final results = await Future.wait([api.modules(), api.configSchema(), api.config()]);
      if (!mounted) return;
      final modules = results[0] as List<ModuleInfo>;
      final external = modules.where((m) => !m.core).toList();
      final sections = results[1] as List<ConfigSection>;
      final config = results[2] as Map<String, dynamic>;
      final tabCount = external.length + (sections.any((c) => c.module == null) ? 1 : 0);
      if (_tabs == null || _tabs!.length != tabCount) {
        _tabs?.dispose();
        _tabs = TabController(length: tabCount, vsync: this);
      }
      setState(() {
        _modules = external;
        _sections = sections;
        _config = config;
        _loading = false;
      });
    } catch (exc) {
      if (mounted) {
        setState(() {
          _error = '$exc';
          _loading = false;
        });
      }
    }
  }

  Future<void> restart() async {
    setState(() => restarting = true);
    try {
      await widget.session.restart();
    } catch (exc) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
    } finally {
      if (mounted) setState(() => restarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    final s = widget.session;
    final modules = _modules ?? const <ModuleInfo>[];
    final sections = _sections ?? const <ConfigSection>[];
    final coreSections = [for (final c in sections) if (c.module == null) c];
    final config = _config ?? const <String, dynamic>{};
    final banner = s.restartPending
        ? Padding(
            padding: const EdgeInsets.fromLTRB(32, 14, 32, 0),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              decoration: BoxDecoration(color: t.panel, border: Border.all(color: t.line), borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  Expanded(child: Text(l.restartNeeded(s.agent.name), style: const TextStyle(fontWeight: FontWeight.w600))),
                  FilledButton(onPressed: restarting ? null : restart, child: Text(restarting ? l.restarting : l.restart)),
                ],
              ),
            ),
          )
        : const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 22, 32, 0),
          child: PageTitle(l.modules, lede: l.modulesLede),
        ),
        banner,
        if (_loading)
          const Padding(padding: EdgeInsets.fromLTRB(32, 14, 32, 0), child: LoadingNote())
        else if (_error != null)
          Padding(padding: const EdgeInsets.fromLTRB(32, 14, 32, 0), child: ErrorNote(_error!, onRetry: load))
        else if (modules.isEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(32, 14, 32, 0), child: EmptyNote(l.noModules))
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: t.text,
              unselectedLabelColor: t.muted,
              indicatorColor: t.leaf,
              dividerColor: t.line,
              tabs: [
                if (coreSections.isNotEmpty) Tab(text: l.coreTab),
                for (final m in modules) Tab(text: m.name),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                if (coreSections.isNotEmpty) _CoreTab(session: s, sections: coreSections, config: config),
                for (final m in modules)
                  _ModuleTab(
                    session: s,
                    module: m,
                    sections: [
                      for (final c in sections)
                        if (c.module == m.name || (m.configSection != null && c.section == m.configSection)) c,
                    ],
                    config: config,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.section});

  final ConfigSection section;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final description = section.description;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(child: Text(section.title, style: Theme.of(context).textTheme.titleMedium)),
        if (description != null && description.isNotEmpty) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: description,
            child: Icon(Icons.info_outline, size: 15, color: t.muted),
          ),
        ],
      ],
    );
  }
}

class _CoreTab extends StatelessWidget {
  const _CoreTab({required this.session, required this.sections, required this.config});

  final AgentSession session;
  final List<ConfigSection> sections;
  final Map<String, dynamic> config;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
      children: [
        for (final c in sections)
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionTitle(section: c),
                const SizedBox(height: 8),
                _ModuleConfigForm(
                  key: ValueKey('core-config:${c.section}'),
                  session: session,
                  section: c,
                  value: config[c.section],
                ),
              ],
            ),
          ),
        Text(l.envNote, style: TextStyle(fontSize: 12, color: t.muted)),
      ],
    );
  }
}

class _ModuleTab extends StatelessWidget {
  const _ModuleTab({required this.session, required this.module, required this.sections, required this.config});

  final AgentSession session;
  final ModuleInfo module;
  final List<ConfigSection> sections;
  final Map<String, dynamic> config;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    final m = module;
    final state = !m.loaded
        ? l.moduleOff
        : switch (m.health.state) {
            'ok' => l.moduleOk,
            'error' => l.moduleError,
            'off' => l.moduleOff,
            _ => l.moduleUnknown,
          };
    final problem = m.health.state == 'error' && (m.health.message ?? '').isNotEmpty ? ' · ${m.health.message}' : '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
      children: [
        Text(m.description, style: TextStyle(fontSize: 13, color: t.muted)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$state$problem',
              style: TextStyle(fontSize: 13, fontWeight: m.health.state == 'error' ? FontWeight.w700 : FontWeight.w600),
            ),
            for (final a in m.actions) _ModuleActionButton(session: session, module: m, action: a),
          ],
        ),
        const SizedBox(height: 22),
        SectionLabel(l.configuration),
        if (sections.isEmpty)
          EmptyNote(l.noModuleConfig)
        else
          for (final c in sections)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionTitle(section: c),
                  const SizedBox(height: 8),
                  _ModuleConfigForm(
                    key: ValueKey('module-config:${m.name}:${c.section}'),
                    session: session,
                    section: c,
                    value: config[c.section],
                  ),
                ],
              ),
            ),
        if (sections.isNotEmpty) Text(l.envNote, style: TextStyle(fontSize: 12, color: t.muted)),
      ],
    );
  }
}

class _ModuleConfigForm extends StatefulWidget {
  const _ModuleConfigForm({super.key, required this.session, required this.section, required this.value});

  final AgentSession session;
  final ConfigSection section;
  final Object? value;

  @override
  State<_ModuleConfigForm> createState() => _ModuleConfigFormState();
}

class _ModuleConfigFormState extends State<_ModuleConfigForm> {
  late Object? value = widget.value;
  bool saving = false;
  String? error;

  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.session.saveSection(widget.section.section, value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.saved)));
    } catch (exc) {
      if (mounted) setState(() => error = '$exc');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: SchemaField(schema: _fieldSchema(widget.section), value: value, onChanged: (update) => setState(() => value = update(value))),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: ErrorNote(error!)),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(key: ValueKey('save-section-${widget.section.section}'), onPressed: saving ? null : save, child: Text(l.save)),
        ),
      ],
    );
  }
}

// Older cores still send the model section without the harness choices or the derived fields hidden: fix it for them.
Map<String, dynamic> _fieldSchema(ConfigSection section) {
  final properties = section.schema['properties'];
  if (section.section != 'ai' || properties is! Map) return section.schema;
  final props = Map<String, dynamic>.from(properties);
  final provider = props['provider'];
  if (provider is Map && provider['enum'] is! List) props['provider'] = {...provider, 'enum': ['pi']};
  for (final key in ['openai_provider_id', 'model_name']) {
    final field = props[key];
    if (field is Map && field['x-hidden'] != true) props[key] = {...field, 'x-hidden': true};
  }
  return {...section.schema, 'properties': props};
}

class _ModuleActionButton extends StatefulWidget {
  const _ModuleActionButton({required this.session, required this.module, required this.action});

  final AgentSession session;
  final ModuleInfo module;
  final ModuleAction action;

  @override
  State<_ModuleActionButton> createState() => _ModuleActionButtonState();
}

class _ModuleActionButtonState extends State<_ModuleActionButton> {
  bool busy = false;

  Future<void> run() async {
    final action = widget.action;
    Object? input;
    final props = action.input?['properties'];
    if (props is Map && props.isNotEmpty) {
      final asked = await showDialog<Object?>(context: context, builder: (_) => _ActionInput(action: action));
      if (asked == null) return;
      input = asked;
    }
    if (!mounted) return;
    setState(() => busy = true);
    String text;
    try {
      final result = await widget.session.api.runAction(widget.module.name, action.name, input: input);
      text = result is String ? result : const JsonEncoder.withIndent('  ').convert(result);
    } catch (exc) {
      text = '$exc';
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(action.title),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: SelectableText(text, style: context.mono.copyWith(fontSize: 13, color: context.tokens.text))),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.close))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.action;
    return Tooltip(
      message: a.description ?? '',
      child: OutlinedButton(onPressed: busy ? null : run, child: Text(a.title)),
    );
  }
}

/// What an action needs before it runs, asked in a form from its input schema.
class _ActionInput extends StatefulWidget {
  const _ActionInput({required this.action});

  final ModuleAction action;

  @override
  State<_ActionInput> createState() => _ActionInputState();
}

class _ActionInputState extends State<_ActionInput> {
  Object? value = <String, dynamic>{};

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final a = widget.action;
    return AlertDialog(
      title: Text(a.title),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if ((a.description ?? '').isNotEmpty) Text(a.description!, style: Theme.of(context).textTheme.bodySmall),
              SchemaField(schema: a.input!, value: value, required: true, onChanged: (update) => setState(() => value = update(value) ?? <String, dynamic>{})),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.of(context).pop(value), child: Text(l.run)),
      ],
    );
  }
}
