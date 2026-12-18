// Settings: this app's own (language, theme), then the connected agent. The agent's configuration forms come next.
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import '../version.dart';
import 'add_famulus.dart';
import 'agent_settings.dart';
import 'common.dart';
import 'shell.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.session});

  final AgentSession session;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tokens;
    final l = context.l;
    final s = app.settings;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        PageTitle(l.navSettings),
        const SizedBox(height: 20),
        SectionLabel(l.thisApp),
        Text(l.thisAppLede, style: TextStyle(fontSize: 13, color: t.muted)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 24,
          runSpacing: 12,
          children: [
            _Select(
              key: const Key('language'),
              label: l.language,
              value: s.language,
              options: {'system': l.languageSystem, 'it': 'Italiano', 'en': 'English'},
              onChanged: (v) => app.setSettings(s.copyWith(language: v)),
            ),
            _Select(
              key: const Key('theme'),
              label: l.theme,
              value: s.theme,
              options: {'system': l.themeSystem, 'dark': l.themeDark, 'light': l.themeLight},
              onChanged: (v) => app.setSettings(s.copyWith(theme: v)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: 504,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.notifications, style: Theme.of(context).textTheme.titleSmall),
                    Text(l.notificationsLede, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              Switch(
                key: const Key('notifications'),
                value: s.notifications,
                onChanged: (v) => app.setSettings(s.copyWith(notifications: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        SectionLabel(l.connectedFamuli, trailing: LinkButton(l.addFamulus, onPressed: () => showAddFamulus(context))),
        for (final d in app.sessions)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
            child: Row(
              children: [
                AgentInitial(name: d.agent.name, current: d == session),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.agent.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text([?d.agent.owner, d.agent.url].join(' · '), style: TextStyle(fontSize: 12, color: t.muted)),
                    ],
                  ),
                ),
                Text(switch (d.connection) {
                  Connection.connecting => l.stateConnecting,
                  Connection.online => l.stateOnline,
                  Connection.offline => l.stateOffline,
                }, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(width: 16),
                TextButton(onPressed: () => app.removeAgent(d.agent.id), child: Text(l.remove)),
              ],
            ),
          ),
        const SizedBox(height: 32),
        Row(
          children: [
            AgentInitial(name: session.agent.name, current: true, size: 26),
            const SizedBox(width: 10),
            Text(session.agent.name, style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
        const SizedBox(height: 14),
        AgentSettings(key: ValueKey('agent-settings:${session.agent.id}'), session: session),
        const SizedBox(height: 28),
        SectionLabel(l.about),
        Text(l.aboutLede(appVersion), style: TextStyle(fontSize: 13, color: t.muted)),
        const SizedBox(height: 6),
        for (final d in app.sessions)
          if (d.status != null)
            Text(
              [l.agentVersion(d.agent.name, d.status!.version), ?d.status!.model].join(' · '),
              style: context.mono,
            ),
      ],
    );
  }
}

class _Select extends StatelessWidget {
  const _Select({super.key, required this.label, required this.value, required this.options, required this.onChanged});

  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: context.tokens.muted)),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            initialValue: value,
            isExpanded: true,
            style: Theme.of(context).textTheme.bodyMedium,
            items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => v == null ? null : onChanged(v),
          ),
        ],
      ),
    );
  }
}
