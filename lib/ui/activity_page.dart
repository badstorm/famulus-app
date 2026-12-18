// Every run of the agent, filtered by origin.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  String? origin;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tokens;
    final l = context.l;
    final runs = widget.session.runs;
    final origins = {for (final r in runs) originLabel(r.origin)}.toList()..sort();
    final shown = origin == null ? runs : runs.where((r) => originLabel(r.origin) == origin).toList();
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
        const SizedBox(height: 14),
        Wrap(spacing: 6, runSpacing: 6, children: [chip(null, l.filterAll), for (final o in origins) chip(o, o)]),
        const SizedBox(height: 12),
        if (shown.isEmpty) widget.session.connection == Connection.connecting ? const LoadingNote() : EmptyNote(l.noRuns),
        for (final run in shown) RunRow(run: run, showId: true, onTap: () => app.openRun(run.id)),
      ],
    );
  }
}
