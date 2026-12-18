// The home of an agent, ordered by urgency: what waits for the owner, what runs, what was done.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../l10n/app_localizations.dart';
import '../state/app_state.dart';
import '../state/agent.dart';
import 'common.dart';
import 'compose.dart';
import 'decision_card.dart';
import 'lists_page.dart';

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
          const SizedBox(height: 22),
          SectionLabel(l.recentFiles, trailing: LinkButton(l.seeAll, onPressed: () => app.go(AppPage.files))),
          _RecentFiles(session: session),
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
            OutlinedButton(onPressed: () => setState(() => composing = !composing), child: Text(composing ? l.cancel : l.newTask)),
          ],
        ),
        if (composing)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: ComposeBox(
              autofocus: true,
              hint: l.newTaskHintLong(s.agent.name),
              onSend: (text, files) async {
                final app = AppScope.of(context);
                final id = await s.startTask(text, attachments: files);
                if (mounted) setState(() => composing = false);
                app.openRun(id);
              },
            ),
          ),
      ],
    );
  }
}

/// The last files the runs wrote; loaded again when the runs change.
class _RecentFiles extends StatefulWidget {
  const _RecentFiles({required this.session});

  final AgentSession session;

  @override
  State<_RecentFiles> createState() => _RecentFilesState();
}

class _RecentFilesState extends State<_RecentFiles> {
  late Future<List<RecentFile>> files;
  List<Run>? _seen;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(_RecentFiles old) {
    super.didUpdateWidget(old);
    if (!identical(_seen, widget.session.runs)) setState(load);
  }

  void load() {
    _seen = widget.session.runs;
    files = widget.session.api.recentFiles(limit: 30).then((all) => all.where((f) => !f.file.isLog).take(5).toList());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<RecentFile>>(
      future: files,
      builder: (context, snap) {
        // A refresh keeps the rows already shown instead of blinking to "loading".
        final items = snap.data;
        if (items == null && snap.connectionState != ConnectionState.done) return const LoadingNote();
        if (snap.hasError) return EmptyNote('${snap.error}');
        if (items == null || items.isEmpty) return EmptyNote(context.l.noFiles);
        return Column(children: [for (final f in items) RecentFileRow(session: widget.session, file: f)]);
      },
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
