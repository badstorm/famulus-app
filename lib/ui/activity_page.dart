// Every run of the agent, filtered by origin.
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import '../state/app_state.dart';
import 'common.dart';

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  String? origin;
  bool loadingOlder = false;

  Future<void> loadOlder() async {
    setState(() => loadingOlder = true);
    try {
      await widget.session.loadOlder();
    } catch (exc) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exc')));
    } finally {
      if (mounted) setState(() => loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tokens;
    final l = context.l;
    final query = app.query.toLowerCase();
    final runs = query.isEmpty
        ? widget.session.runs
        : widget.session.runs.where((r) => '${r.headline}\n${r.prompt}\n${r.answer}\n${r.workspaceName}'.toLowerCase().contains(query)).toList();
    final origins = {for (final r in runs) r.originName}.toList()..sort();
    final shown = origin == null ? runs : runs.where((r) => r.originName == origin).toList();
    Widget chip(String? value, String label) => ChoiceChip(
          label: Text(label),
          selected: origin == value,
          showCheckmark: false,
          selectedColor: t.selected,
          onSelected: (_) => setState(() => origin = value),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        PageTitle(l.navActivity),
        if (app.query.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Text(l.searching(app.query), style: TextStyle(color: t.muted)),
              const SizedBox(width: 10),
              LinkButton(l.clearSearch, onPressed: () => app.go(AppPage.activity)),
            ]),
          ),
        const SizedBox(height: 14),
        Wrap(spacing: 6, runSpacing: 6, children: [chip(null, l.filterAll), for (final o in origins) chip(o, o)]),
        const SizedBox(height: 12),
        if (shown.isEmpty) widget.session.connection == Connection.connecting ? const LoadingNote() : EmptyNote(l.noRuns),
        for (final run in shown) RunRow(run: run, showId: true, onTap: () => app.openRun(run.id)),
        // The search and the filter look at the runs loaded so far: more loads older ones.
        if (widget.session.hasOlder && widget.session.runs.length >= 50)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(onPressed: loadingOlder ? null : loadOlder, child: Text(l.loadMore)),
            ),
          ),
      ],
    );
  }
}
