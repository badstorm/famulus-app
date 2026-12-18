// Informational page: the app, the Famulus server in view and the external modules installed on it.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../brand/theme.dart';
import '../l10n/app_localizations.dart';
import '../state/agent.dart';
import '../version.dart';
import 'common.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  late Future<List<ModuleInfo>> modules = widget.session.api.modules();

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    final s = widget.session;
    final status = s.status;
    final agent = s.agent;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        PageTitle(l.about),
        const SizedBox(height: 20),
        SectionLabel(l.thisApp),
        Text(l.aboutLede(appVersion), style: TextStyle(fontSize: 13, color: t.muted)),
        const SizedBox(height: 24),
        SectionLabel(l.server),
        _InfoRow(label: l.nameLabel, value: agent.name),
        _InfoRow(label: l.address, value: agent.url),
        if (agent.owner != null) _InfoRow(label: l.ownerLabel, value: agent.owner!),
        _InfoRow(label: l.versionLabel, value: status?.version ?? '—'),
        if (status?.model != null) _InfoRow(label: l.modelLabel, value: status!.model!),
        _InfoRow(label: l.instanceId, value: agent.id),
        const SizedBox(height: 24),
        SectionLabel(l.installedModules),
        Text(l.installedModulesLede, style: TextStyle(fontSize: 13, color: t.muted)),
        const SizedBox(height: 6),
        FutureBuilder<List<ModuleInfo>>(
          future: modules,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const LoadingNote();
            if (snap.hasError) {
              return ErrorNote('${snap.error}', onRetry: () => setState(() => modules = widget.session.api.modules()));
            }
            final external = snap.data!.where((m) => !m.core).toList();
            if (external.isEmpty) return EmptyNote(l.noModules);
            return Column(
              children: [
                for (final m in external)
                  ItemRow(
                    name: m.name,
                    nameWidth: 160,
                    description: m.description,
                    trailing: Text(_state(l, m), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  String _state(AppLocalizations l, ModuleInfo m) => !m.loaded
      ? l.moduleOff
      : switch (m.health.state) {
          'ok' => l.moduleOk,
          'error' => l.moduleError,
          'off' => l.moduleOff,
          _ => l.moduleUnknown,
        };
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 140, child: Text(label, style: context.mono)),
          Expanded(child: SelectableText(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
