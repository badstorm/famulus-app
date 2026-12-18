// Files, workspaces and skills: the files the runs wrote, the workspaces' folders, the owner's skills.
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../brand/theme.dart';
import '../state/agent.dart';
import 'common.dart';
import 'download.dart';

/// The files the latest runs wrote, newest first, a page at a time.
class FilesPage extends StatefulWidget {
  const FilesPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  static const page = 30;
  final List<RecentFile> files = [];
  bool loading = true;
  bool more = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool next = false}) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final got = await widget.session.api.recentFiles(limit: page, before: next && files.isNotEmpty ? files.last.file.modifiedAt : null);
      if (!mounted) return;
      setState(() {
        if (!next) files.clear();
        files.addAll(got);
        more = got.length == page;
      });
    } catch (exc) {
      if (mounted) setState(() => error = '$exc');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        PageTitle(l.navFiles, lede: l.filesLede),
        const SizedBox(height: 14),
        if (error != null) ErrorNote(error!, onRetry: load),
        if (!loading && error == null && files.isEmpty) EmptyNote(l.noFiles),
        for (final f in files) RecentFileRow(session: widget.session, file: f),
        if (loading) const LoadingNote(),
        if (more && !loading) Padding(padding: const EdgeInsets.only(top: 10), child: Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: () => load(next: true), child: Text(l.loadMore)))),
      ],
    );
  }
}

/// A file a run wrote: its name and folder, the run and workspace it comes from, when, and Download.
class RecentFileRow extends StatelessWidget {
  const RecentFileRow({super.key, required this.session, required this.file});

  final AgentSession session;
  final RecentFile file;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tokens;
    final l = context.l;
    final f = file.file;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => app.openRun(file.runId),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.line))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 82, child: Text(f.modifiedAt == null ? '' : timeLabel(context, f.modifiedAt!), style: context.mono)),
              Padding(padding: const EdgeInsets.only(top: 1, right: 8), child: Icon(Icons.description_outlined, size: 16, color: t.muted)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
                    Text(
                      [file.workspace.name, if (f.folder.isNotEmpty) f.folder, l.fromRun(file.runId), if (file.runTitle.isNotEmpty) file.runTitle].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: t.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(sizeLabel(f.size), style: context.mono),
              const SizedBox(width: 12),
              LinkButton(l.download, onPressed: () => saveFile(context, session, file.workspace.id, f)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The workspaces; one opens on its folders and files.
class WorkspacesPage extends StatefulWidget {
  const WorkspacesPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<WorkspacesPage> createState() => _WorkspacesPageState();
}

class _WorkspacesPageState extends State<WorkspacesPage> {
  late Future<List<Workspace>> workspaces = widget.session.api.workspaces();
  Workspace? open;
  String path = '';
  Future<List<WorkspaceFile>>? entries;

  void browse(Workspace? w, [String to = '']) => setState(() {
        open = w;
        path = to;
        entries = w == null ? null : widget.session.api.folder(w.id, to);
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final w = open;
    if (w == null) {
      return FutureBuilder<List<Workspace>>(
        future: workspaces,
        builder: (context, snap) {
          final items = snap.data ?? const <Workspace>[];
          return ListView(
            padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
            children: [
              PageTitle(l.navWorkspaces, lede: l.workspacesLede),
              const SizedBox(height: 14),
              if (snap.connectionState != ConnectionState.done) const LoadingNote(),
              if (snap.hasError) ErrorNote('${snap.error}', onRetry: () => setState(() => workspaces = widget.session.api.workspaces())),
              if (snap.connectionState == ConnectionState.done && !snap.hasError && items.isEmpty) EmptyNote(l.emptyList),
              for (final item in items)
                ItemRow(
                  leading: Icon(Icons.folder_outlined, size: 16, color: context.tokens.muted),
                  name: item.name,
                  description: item.key,
                  onTap: () => browse(item),
                ),
            ],
          );
        },
      );
    }
    final parts = path.isEmpty ? const <String>[] : path.split('/');
    return FutureBuilder<List<WorkspaceFile>>(
      future: entries,
      builder: (context, snap) {
        final items = [...?snap.data]..sort((a, b) => a.dir == b.dir ? a.name.toLowerCase().compareTo(b.name.toLowerCase()) : (a.dir ? -1 : 1));
        return ListView(
          padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
          children: [
            PageTitle(w.name, lede: w.key),
            const SizedBox(height: 10),
            // Where we are: the workspaces, the workspace, each folder down to this one.
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                LinkButton(l.allWorkspaces, onPressed: () => browse(null)),
                _slash(context),
                LinkButton(w.name, onPressed: () => browse(w)),
                for (var i = 0; i < parts.length; i++) ...[
                  _slash(context),
                  LinkButton(parts[i], onPressed: () => browse(w, parts.sublist(0, i + 1).join('/'))),
                ],
              ],
            ),
            const SizedBox(height: 10),
            if (snap.connectionState != ConnectionState.done) const LoadingNote(),
            if (snap.hasError) ErrorNote('${snap.error}', onRetry: () => browse(w, path)),
            if (snap.connectionState == ConnectionState.done && !snap.hasError && items.isEmpty) EmptyNote(l.emptyFolder),
            for (final f in items)
              ItemRow(
                leading: Icon(f.dir ? Icons.folder_outlined : Icons.description_outlined, size: 16, color: context.tokens.muted),
                name: f.name,
                nameWidth: 320,
                description: [if (f.modifiedAt != null) timeLabel(context, f.modifiedAt!), if (!f.dir) sizeLabel(f.size)].join(' · '),
                trailing: f.dir ? null : LinkButton(l.download, onPressed: () => saveFile(context, widget.session, w.id, f)),
                onTap: f.dir ? () => browse(w, f.path) : null,
              ),
          ],
        );
      },
    );
  }

  Widget _slash(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('/', style: TextStyle(color: context.tokens.muted)));
}

class SkillsPage extends StatelessWidget {
  const SkillsPage({super.key, required this.session});

  final AgentSession session;

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return FutureBuilder<List<NamedItem>>(
      key: ValueKey('${session.agent.id}:skills'),
      future: session.api.skills(),
      builder: (context, snap) {
        final items = snap.data ?? const <NamedItem>[];
        return ListView(
          padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
          children: [
            PageTitle(l.navSkills, lede: l.skillsLede),
            const SizedBox(height: 14),
            if (snap.connectionState != ConnectionState.done) const LoadingNote(),
            if (snap.hasError) ErrorNote('${snap.error}'),
            if (snap.connectionState == ConnectionState.done && !snap.hasError && items.isEmpty) EmptyNote(l.emptyList),
            for (final item in items) ItemRow(name: item.name, description: item.description),
          ],
        );
      },
    );
  }
}
