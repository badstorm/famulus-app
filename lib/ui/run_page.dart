// A run's page: the brand's run card. What came in, what the agent did, who decided.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';
import 'decision_card.dart';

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
  String? error;
  List<Run>? _seen;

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
      final results = await Future.wait([api.run(widget.runId), api.runEvents(widget.runId)]);
      if (!mounted) return;
      setState(() {
        run = results[0] as Run;
        events = results[1] as List<RunEvent>;
        error = null;
      });
    } catch (exc) {
      if (mounted) setState(() => error = '$exc');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tokens;
    final l = context.l;
    final r = run;
    final open = widget.session.requests.where((q) => q.open && q.runId == widget.runId).toList();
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
              Text('${l.runTitle(r.id)} · ${originLabel(r.origin)} · ${timeLabel(context, r.createdAt)}'.toUpperCase(), style: context.label),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text(r.headline, style: Theme.of(context).textTheme.headlineSmall)),
                  const SizedBox(width: 14),
                  Text(statusWord(l, r.status), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                    _Part(label: l.whatItDid, child: _Did(run: r, events: events)),
                    _Part(label: l.decided, shaded: true, last: true, child: Text(_decided(context, r))),
                  ],
                ),
              ),
              for (final q in open)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: DecisionCard(key: ValueKey(q.id), session: widget.session, request: q),
                ),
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

class _Did extends StatelessWidget {
  const _Did({required this.run, required this.events});

  final Run run;
  final List<RunEvent> events;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final tools = [for (final e in events) if (e.type == 'tool_start') '${e.data['name'] ?? ''}'];
    final answer = run.status == RunStatus.error ? (run.error ?? '') : run.answer.trim();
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
        if (answer.isEmpty) Text(context.l.noAnswerYet, style: TextStyle(color: t.muted)) else SelectableText(answer),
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
