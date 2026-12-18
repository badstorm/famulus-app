// The famulus in view, in Settings: its modules with their actions, and its config file one section at a time, in
// forms built from the schemas it declares. A saved section applies after a restart.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';
import 'schema_form.dart';

class AgentSettings extends StatefulWidget {
  const AgentSettings({super.key, required this.session});

  final AgentSession session;

  @override
  State<AgentSettings> createState() => _AgentSettingsState();
}

class _AgentSettingsState extends State<AgentSettings> {
  late Future<List<ModuleInfo>> modules;
  late Future<(List<ConfigSection>, Map<String, dynamic>)> config;
  List<DeviceToken>? deviceList;
  String? devicesError;
  bool devicesLoading = true;
  ConfigSection? editing;
  bool restarting = false;
  final currentPassword = TextEditingController();
  final newPassword = TextEditingController();
  bool changingPassword = false;
  String? passwordError;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    currentPassword.dispose();
    newPassword.dispose();
    super.dispose();
  }

  void load() {
    final api = widget.session.api;
    modules = api.modules();
    config = Future.wait([api.configSchema(), api.config()]).then((r) => (r[0] as List<ConfigSection>, r[1] as Map<String, dynamic>));
    loadDevices();
  }

  Future<void> loadDevices() async {
    devicesLoading = true;
    devicesError = null;
    try {
      final got = await widget.session.api.tokens();
      if (!mounted) return;
      setState(() {
        deviceList = got;
        devicesLoading = false;
      });
    } catch (exc) {
      if (!mounted) return;
      setState(() {
        devicesError = '$exc';
        devicesLoading = false;
      });
    }
  }

  Future<void> changePassword() async {
    final current = currentPassword.text;
    final next = newPassword.text;
    if (current.isEmpty || next.isEmpty) {
      setState(() => passwordError = context.l.ownerPasswordLede);
      return;
    }
    setState(() {
      changingPassword = true;
      passwordError = null;
    });
    try {
      await widget.session.api.changePassword(current: current, password: next);
      if (!mounted) return;
      currentPassword.clear();
      newPassword.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.passwordChanged)));
    } catch (exc) {
      if (mounted) setState(() => passwordError = '$exc');
    } finally {
      if (mounted) setState(() => changingPassword = false);
    }
  }

  Future<void> revoke(DeviceToken token) async {
    final before = deviceList;
    setState(() {
      deviceList = [
        for (final t in before ?? const <DeviceToken>[]) t.id == token.id ? t.copyWith(revokedAt: DateTime.now()) : t,
      ];
    });
    try {
      await widget.session.api.revokeToken(token.id);
    } catch (exc) {
      if (mounted) {
        setState(() => deviceList = before);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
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
    final section = editing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.restartPending)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            decoration: BoxDecoration(color: t.panel, border: Border.all(color: t.line), borderRadius: BorderRadius.circular(10)),
            child: Row(
              children: [
                Expanded(child: Text(l.restartNeeded(s.agent.name), style: const TextStyle(fontWeight: FontWeight.w600))),
                FilledButton(onPressed: restarting ? null : restart, child: Text(restarting ? l.restarting : l.restart)),
              ],
            ),
          ),
        if (section != null)
          FutureBuilder(
            future: config,
            builder: (context, snap) => snap.data == null
                ? const LoadingNote()
                : SectionEditor(
                    key: ValueKey(section.section),
                    session: s,
                    section: section,
                    value: snap.data!.$2[section.section],
                    onClose: (saved) => setState(() {
                      editing = null;
                      if (saved) load();
                    }),
                  ),
          )
        else ...[
          SectionLabel(l.modules),
          Text(l.modulesLede, style: TextStyle(fontSize: 13, color: t.muted)),
          const SizedBox(height: 6),
          FutureBuilder<List<ModuleInfo>>(
            future: modules,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const LoadingNote();
              if (snap.hasError) return ErrorNote('${snap.error}', onRetry: () => setState(load));
              return Column(children: [for (final m in snap.data!) _ModuleRow(session: s, module: m)]);
            },
          ),
          const SizedBox(height: 28),
          SectionLabel(l.configuration),
          Text(l.configurationLede, style: TextStyle(fontSize: 13, color: t.muted)),
          const SizedBox(height: 2),
          Text(l.envNote, style: TextStyle(fontSize: 12, color: t.muted)),
          const SizedBox(height: 6),
          FutureBuilder(
            future: config,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const LoadingNote();
              if (snap.hasError) return ErrorNote('${snap.error}', onRetry: () => setState(load));
              return Column(
                children: [
                  for (final c in snap.data!.$1)
                    ItemRow(
                      name: c.title,
                      nameWidth: 200,
                      description: c.description ?? '',
                      trailing: Text(c.module ?? l.coreSection, style: context.mono),
                      onTap: () => setState(() => editing = c),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          SectionLabel(l.devices),
          Text(l.devicesLede, style: TextStyle(fontSize: 13, color: t.muted)),
          const SizedBox(height: 6),
          if (devicesLoading)
            const LoadingNote()
          else if (devicesError != null)
            ErrorNote(devicesError!, onRetry: loadDevices)
          else if ((deviceList ?? const <DeviceToken>[]).isEmpty)
            EmptyNote(l.noDevices)
          else
            Column(
              children: [
                for (final token in deviceList!)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                [token.device, if (token.id == s.agent.tokenId) l.thisDevice].join(' · '),
                                style: const TextStyle(fontWeight: FontWeight.w500),
                              ),
                              Text(
                                [
                                  l.deviceCreated(timeLabel(context, token.createdAt)),
                                  if (token.revokedAt != null)
                                    l.deviceRevoked(timeLabel(context, token.revokedAt!))
                                  else if (token.lastUsedAt != null)
                                    l.deviceLastUsed(timeLabel(context, token.lastUsedAt!))
                                  else
                                    l.deviceNeverUsed,
                                ].join(' · '),
                                style: TextStyle(fontSize: 12, color: t.muted),
                              ),
                            ],
                          ),
                        ),
                        if (token.active && token.id != s.agent.tokenId)
                          LinkButton(l.revoke, onPressed: () => revoke(token)),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 28),
          SectionLabel(l.ownerPassword),
          Text(l.ownerPasswordLede, style: TextStyle(fontSize: 13, color: t.muted)),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('current-password'),
                  controller: currentPassword,
                  obscureText: true,
                  decoration: InputDecoration(labelText: l.currentPassword),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('new-password'),
                  controller: newPassword,
                  obscureText: true,
                  decoration: InputDecoration(labelText: l.newPassword),
                ),
                if (passwordError != null) Padding(padding: const EdgeInsets.only(top: 8), child: ErrorNote(passwordError!)),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: const Key('change-password'),
                    onPressed: changingPassword ? null : changePassword,
                    child: Text(l.changePassword),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ModuleRow extends StatefulWidget {
  const _ModuleRow({required this.session, required this.module});

  final AgentSession session;
  final ModuleInfo module;

  @override
  State<_ModuleRow> createState() => _ModuleRowState();
}

class _ModuleRowState extends State<_ModuleRow> {
  bool busy = false;

  Future<void> run(ModuleAction action) async {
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
    final l = context.l;
    final m = widget.module;
    final state = !m.loaded
        ? l.moduleOff
        : switch (m.health.state) {
            'ok' => l.moduleOk,
            'error' => l.moduleError,
            'off' => l.moduleOff,
            _ => l.moduleUnknown,
          };
    final problem = m.health.state == 'error' && (m.health.message ?? '').isNotEmpty ? ' · ${m.health.message}' : '';
    return ItemRow(
      name: m.name,
      nameWidth: 200,
      description: '${m.description}$problem',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final a in m.actions)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Tooltip(
                message: a.description ?? '',
                child: OutlinedButton(onPressed: busy ? null : () => run(a), child: Text(a.title)),
              ),
            ),
          SizedBox(
            width: 110,
            child: Text(state, textAlign: TextAlign.right, style: TextStyle(fontSize: 13, fontWeight: m.health.state == 'error' ? FontWeight.w700 : FontWeight.w600)),
          ),
        ],
      ),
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

/// One config section in its form, saved whole.
class SectionEditor extends StatefulWidget {
  const SectionEditor({super.key, required this.session, required this.section, required this.value, required this.onClose});

  final AgentSession session;
  final ConfigSection section;
  final Object? value;

  /// Back to the list; true when the section was saved.
  final ValueChanged<bool> onClose;

  @override
  State<SectionEditor> createState() => _SectionEditorState();
}

class _SectionEditorState extends State<SectionEditor> {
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
      widget.onClose(true);
    } catch (exc) {
      if (mounted) setState(() => error = exc is Exception ? exc.toString() : '$exc');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final c = widget.section;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(onPressed: () => widget.onClose(false), icon: const Icon(Icons.arrow_back, size: 16), label: Text(l.configuration)),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(c.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(width: 10),
            Text(c.section, style: context.mono),
          ],
        ),
        if ((c.description ?? '').isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(c.description!, style: TextStyle(color: context.tokens.muted))),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: SchemaField(schema: c.schema, value: value, onChanged: (update) => setState(() => value = update(value))),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: ErrorNote(error!)),
        const SizedBox(height: 18),
        Row(
          children: [
            FilledButton(onPressed: saving ? null : save, child: Text(l.save)),
            const SizedBox(width: 8),
            TextButton(onPressed: saving ? null : () => widget.onClose(false), child: Text(l.cancel)),
          ],
        ),
      ],
    );
  }
}
