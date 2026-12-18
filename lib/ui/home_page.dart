// The home of an agent, ordered by urgency: what waits for the owner, what runs, what was done.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../l10n/app_localizations.dart';
import '../state/app_state.dart';
import '../state/agent.dart';
import 'common.dart';
import 'decision_card.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.session});

  final AgentSession session;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final l = context.l;
    final open = session.requests.where((r) => r.open).toList();
    final active = session.activeRuns;
    final recent = session.finishedRuns.take(6).toList();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(session: session),
          const SizedBox(height: 22),
          SectionLabel('${l.toDecide} · ${open.length}'),
          if (open.isEmpty) EmptyNote(l.nothingToDecide),
          for (final r in open)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DecisionCard(key: ValueKey(r.id), session: session, request: r, onOpenRun: () => app.openRun(r.runId)),
            ),
          const SizedBox(height: 18),
          SectionLabel(l.running),
          if (active.isEmpty) EmptyNote(l.agentFree),
          for (final run in active)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: RunRow(run: run, boxed: true, onTap: () => app.openRun(run.id)),
            ),
          const SizedBox(height: 22),
          SectionLabel(l.recentRuns, trailing: LinkButton(l.seeAll, onPressed: () => app.go(AppPage.activity))),
          if (recent.isEmpty) session.connection == Connection.connecting ? const LoadingNote() : EmptyNote(l.noRuns),
          for (final run in recent) RunRow(run: run, onTap: () => app.openRun(run.id)),
        ],
      ),
    );
  }
}

class _Header extends StatefulWidget {
  const _Header({required this.session});

  final AgentSession session;

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  bool composing = false;
  bool sending = false;
  final task = TextEditingController();

  @override
  void dispose() {
    task.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = task.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      final id = await widget.session.startTask(text);
      task.clear();
      if (!mounted) return;
      setState(() => composing = false);
      AppScope.of(context).openRun(id);
    } catch (exc) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final s = widget.session;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.agent.name, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 4),
                  Text.rich(stateLine(l, s), style: TextStyle(fontSize: 13, color: t.muted)),
                ],
              ),
            ),
            OutlinedButton(onPressed: () => setState(() => composing = !composing), child: Text(l.newTask)),
          ],
        ),
        if (composing)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: task,
                    autofocus: true,
                    onSubmitted: (_) => send(),
                    decoration: InputDecoration(hintText: l.newTaskHint(s.agent.name)),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton(onPressed: sending ? null : send, child: Text(l.send)),
              ],
            ),
          ),
      ],
    );
  }
}

/// The agent's state on one line; a problem is a word in bold, never a colour.
TextSpan stateLine(AppLocalizations l, AgentSession s) {
  final status = s.status;
  final state = switch (s.connection) {
    Connection.connecting => l.stateConnecting,
    Connection.online => l.stateOnline,
    Connection.offline => l.stateOffline,
  };
  final parts = <String>[state, s.agent.host];
  if (status != null) {
    parts.add(status.version);
    if (status.model != null) parts.add(status.model!);
    parts.add(l.modulesAnswering(status.activeModules.where((m) => m.answering).length));
  }
  final problems = [
    if (s.connection == Connection.offline && s.error != null) s.error!,
    for (final m in status?.problems ?? const <ModuleHealth>[]) l.moduleProblem(m.name, m.message ?? l.moduleNotAnswering),
  ];
  return TextSpan(children: [
    TextSpan(text: parts.join(' · ')),
    for (final p in problems) ...[
      const TextSpan(text: ' · '),
      TextSpan(text: p, style: const TextStyle(fontWeight: FontWeight.w700)),
    ],
  ]);
}
