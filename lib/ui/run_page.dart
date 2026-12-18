// A run's page: the brand's run card. What came in, what the agent did, what it wrote, who decided; then the owner
// follows up.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';
import 'compose.dart';
import 'decision_card.dart';
import 'download.dart';
import 'markdown.dart';

class RunPage extends StatefulWidget {
  const RunPage({super.key, required this.session, required this.runId});

  final AgentSession session;
  final int runId;

  @override
  State<RunPage> createState() => _RunPageState();
}

class _RunPageState extends State<RunPage> {
  Run? run;
  List<RunEvent> events = const [];
  List<AppNotification> notifications = const [];
  String? error;
  List<Run>? _seen;
  bool stopping = false;

  /// How many live tool calls the history already had when it was loaded: the ones after it are new.
  int _liveMark = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(RunPage old) {
    super.didUpdateWidget(old);
    // The session refreshed on a live event: this run may have moved on.
    if (!identical(_seen, widget.session.runs)) load();
  }

  Future<void> load() async {
    _seen = widget.session.runs;
    try {
      final api = widget.session.api;
      final results = await Future.wait([api.run(widget.runId), api.runEvents(widget.runId), api.notifications(runId: widget.runId)]);
      if (!mounted) return;
      final r = results[0] as Run;
      setState(() {
        run = r;
        events = results[1] as List<RunEvent>;
        notifications = (results[2] as NotificationFeed).items;
        error = null;
        if (r.active) _liveMark = widget.session.live(r.id).tools.length;
      });
    } catch (exc) {
      if (mounted) setState(() => error = '$exc');
    }
  }

  Future<void> stop() async {
    setState(() => stopping = true);
    try {
      await widget.session.cancel(widget.runId);
    } catch (exc) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
    } finally {
      if (mounted) setState(() => stopping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tokens;
    final l = context.l;
    final r = run;
    final open = widget.session.requests.where((q) => q.open && q.runId == widget.runId).toList();
    final live = widget.session.notifications.where((n) => n.runId == widget.runId);
    final updates = (<int, AppNotification>{for (final n in [...notifications, ...live]) n.id: n}).values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 18, 32, 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: app.back, icon: const Icon(Icons.arrow_back, size: 16), label: Text(l.back))),
            const SizedBox(height: 6),
            if (error != null) ErrorNote(error!, onRetry: load),
            if (r == null && error == null) const LoadingNote(),
            if (r != null) ...[
              Row(
                children: [
                  Text('${l.runTitle(r.id)} · ${r.originName} · ${timeLabel(context, r.createdAt)}'.toUpperCase(), style: context.label),
                  if (r.parentRunId != null) ...[
                    const SizedBox(width: 12),
                    LinkButton(l.continues(r.parentRunId!), onPressed: () => app.openRun(r.parentRunId!)),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: Text(r.headline, style: Theme.of(context).textTheme.headlineSmall)),
                  const SizedBox(width: 14),
                  Text(statusWord(l, r.status), style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (r.cancellable) ...[
                    const SizedBox(width: 12),
                    OutlinedButton(onPressed: stopping ? null : stop, child: Text(l.stop)),
                  ],
                ],
              ),
              const SizedBox(height: 18),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(14)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Part(label: l.cameIn, child: SelectableText(opening(r.prompt, 600))),
                    _Part(
                      label: l.whatItDid,
                      child: r.active
                          ? ListenableBuilder(
                              listenable: widget.session.live(r.id),
                              builder: (context, _) {
                                final live = widget.session.live(r.id);
                                return _Did(run: r, events: events, liveTools: live.tools.skip(_liveMark).toList(), liveText: live.text);
                              },
                            )
                          : _Did(run: r, events: events),
                    ),
                    if (updates.isNotEmpty)
                      _Part(
                        label: l.updates,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final n in updates)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(width: 82, child: Text(timeLabel(context, n.createdAt), style: context.mono)),
                                    const SizedBox(width: 8),
                                    Expanded(child: SelectableText(n.text)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (r.visibleWritten.isNotEmpty)
                      _Part(
                        label: l.wrote,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [for (final f in r.visibleWritten) _FileLine(session: widget.session, run: r, file: f)],
                        ),
                      ),
                    _Part(label: l.decided, shaded: true, last: true, child: Text(_decided(context, r))),
                  ],
                ),
              ),
              for (final q in open)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: DecisionCard(key: ValueKey(q.id), session: widget.session, request: q),
                ),
              if (r.children.isNotEmpty) ...[
                const SizedBox(height: 22),
                SectionLabel(l.continuedIn),
                for (final c in r.children)
                  ItemRow(
                    name: l.runTitle(c.id),
                    nameWidth: 120,
                    description: timeLabel(context, c.createdAt),
                    trailing: Text(statusWord(l, c.status), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    onTap: () => app.openRun(c.id),
                  ),
              ],
              const SizedBox(height: 22),
              SectionLabel(l.followUp),
              if (r.finished)
                ComposeBox(
                  key: ValueKey('follow-up-${r.id}'),
                  hint: l.followUpHint(widget.session.agent.name),
                  onSend: (text, files) async {
                    final id = await widget.session.followUp(r.id, text, attachments: files);
                    app.openRun(id);
                  },
                )
              else
                EmptyNote(l.followUpWaits),
            ],
          ],
        ),
      ),
    );
  }

  String _decided(BuildContext context, Run r) {
    final l = context.l;
    final owner = widget.session.agent.owner ?? '';
    final decisions = events.where((e) => e.type == 'approval' && e.data['status'] != 'open').toList();
    final waiting = events.any((e) => e.type == 'approval' && e.data['status'] == 'open') &&
        widget.session.requests.any((q) => q.open && q.runId == r.id);
    if (decisions.isEmpty) return waiting ? l.waitingFor(owner) : l.noDecision;
    return [
      for (final d in decisions)
        '${d.data['action'] ?? ''}: ${d.data['approved'] == true ? l.approvedBy(owner) : l.rejectedBy(owner)} · ${timeLabel(context, d.at)}'
            '${(d.data['note'] ?? '').toString().trim().isEmpty ? '' : ' · “${d.data['note']}”'}',
    ].join('\n');
  }
}

class _FileLine extends StatelessWidget {
  const _FileLine({required this.session, required this.run, required this.file});

  final AgentSession session;
  final Run run;
  final WorkspaceFile file;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(Icons.description_outlined, size: 16, color: t.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(file.path, overflow: TextOverflow.ellipsis, style: context.mono.copyWith(fontSize: 13, color: t.text))),
          Text(sizeLabel(file.size), style: context.mono),
          const SizedBox(width: 12),
          if (run.workspaceId != null) LinkButton(context.l.download, onPressed: () => saveFile(context, session, run.workspaceId!, file)),
        ],
      ),
    );
  }
}

class _Did extends StatelessWidget {
  const _Did({required this.run, required this.events, this.liveTools = const [], this.liveText = ''});

  final Run run;
  final List<RunEvent> events;

  /// While the run runs: the tools it called since its history was loaded, and the text it is writing.
  final List<String> liveTools;
  final String liveText;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = context.l;
    final tools = [for (final e in events) if (e.type == 'tool_start') '${e.data['name'] ?? ''}', ...liveTools];
    final answer = run.status == RunStatus.error ? (run.error ?? '') : run.answer.trim();
    final writing = liveText.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tools.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final name in tools)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(border: Border.all(color: t.line), borderRadius: BorderRadius.circular(6)),
                    child: Text(name, style: context.mono),
                  ),
              ],
            ),
          ),
        if (answer.isNotEmpty)
          FamulusMarkdown(answer)
        else if (writing.isNotEmpty) ...[
          Text(l.writing.toUpperCase(), style: context.label),
          const SizedBox(height: 4),
          FamulusMarkdown(writing),
        ] else
          Text(l.noAnswerYet, style: TextStyle(color: t.muted)),
      ],
    );
  }
}

class _Part extends StatelessWidget {
  const _Part({required this.label, required this.child, this.shaded = false, this.last = false});

  final String label;
  final Widget child;
  final bool shaded;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: shaded ? t.panel : null,
        border: last ? null : Border(bottom: BorderSide(color: t.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 150, child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(label.toUpperCase(), style: context.label))),
          const SizedBox(width: 16),
          Expanded(child: child),
        ],
      ),
    );
  }
}
