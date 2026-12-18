// Files, workspaces and skills: lists for now, editing comes later.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';

class FilesPage extends StatelessWidget {
  const FilesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    // The agent cannot list the files its runs wrote yet (duckpage/famulus#42).
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [PageTitle(l.navFiles, lede: l.filesLede), const SizedBox(height: 14), EmptyNote(l.filesSoon)],
    );
  }
}

class ListsPage extends StatelessWidget {
  const ListsPage({super.key, required this.session, required this.skills});

  final AgentSession session;
  final bool skills;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    return FutureBuilder<List<NamedItem>>(
      key: ValueKey('${session.agent.id}:$skills'),
      future: skills ? session.api.skills() : session.api.workspaces(),
      builder: (context, snap) {
        final items = snap.data ?? const <NamedItem>[];
        return ListView(
          padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
          children: [
            PageTitle(skills ? l.navSkills : l.navWorkspaces, lede: skills ? l.skillsLede : l.workspacesLede),
            const SizedBox(height: 14),
            if (snap.hasError) EmptyNote('${snap.error}'),
            if (snap.connectionState == ConnectionState.done && !snap.hasError && items.isEmpty) EmptyNote(l.emptyList),
            for (final item in items)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 260, child: Text(item.name, style: context.mono.copyWith(fontSize: 13, color: t.text))),
                    const SizedBox(width: 12),
                    Expanded(child: Text(item.description, style: TextStyle(fontSize: 13, color: t.muted))),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
