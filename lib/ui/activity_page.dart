// Every run of the agent, filtered by origin; a search asks the core for runs beyond the ones loaded.
import 'package:material_ui/material_ui.dart';

import '../api/client.dart';
import '../api/models.dart';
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
  String? _query;
  AgentApi? _api;
  Future<List<Run>>? _found;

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
    final query = app.query.trim();
    if (query.isNotEmpty) {
      final api = widget.session.api;
      if (_query != query || _api != api) {
        _query = query;
        _api = api;
        _found = api.searchRuns(query, limit: 20);
      }
      return FutureBuilder<List<Run>>(
        future: _found,
        builder: (context, snap) {
          final all = snap.data ?? const <Run>[];
          final origins = {for (final r in all) r.originName}.toList()..sort();
          final shown = origin == null ? all : all.where((r) => r.originName == origin).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
            children: [
              PageTitle(l.navActivity),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  Expanded(child: Text(l.searching(app.query), style: TextStyle(color: t.muted))),
                  const SizedBox(width: 10),
                  LinkButton(l.clearSearch, onPressed: () => app.go(AppPage.activity)),
                ]),
              ),
              const SizedBox(height: 14),
              if (origins.isNotEmpty)
                Wrap(spacing: 6, runSpacing: 6, children: [chip(context, null, l.filterAll), for (final o in origins) chip(context, o, o)]),
              const SizedBox(height: 12),
              if (snap.connectionState != ConnectionState.done) const LoadingNote(),
              if (snap.hasError) ErrorNote('${snap.error}', onRetry: () => setState(() => _query = null)),
              if (snap.connectionState == ConnectionState.done && !snap.hasError && shown.isEmpty) EmptyNote(l.noResults),
              for (final run in shown) RunRow(run: run, showId: true, onTap: () => app.openRun(run.id)),
            ],
          );
        },
      );
    }
    final runs = widget.session.runs;
    final origins = {for (final r in runs) r.originName}.toList()..sort();
    final shown = origin == null ? runs : runs.where((r) => r.originName == origin).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        PageTitle(l.navActivity),
        const SizedBox(height: 14),
        Wrap(spacing: 6, runSpacing: 6, children: [chip(context, null, l.filterAll), for (final o in origins) chip(context, o, o)]),
        const SizedBox(height: 12),
        if (shown.isEmpty) widget.session.connection == Connection.connecting ? const LoadingNote() : EmptyNote(l.noRuns),
        for (final run in shown) RunRow(run: run, showId: true, onTap: () => app.openRun(run.id)),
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

  Widget chip(BuildContext context, String? value, String label) {
    final t = context.tokens;
    return ChoiceChip(
      label: Text(label),
      selected: origin == value,
      showCheckmark: false,
      selectedColor: t.selected,
      onSelected: (_) => setState(() => origin = value),
    );
  }
}
