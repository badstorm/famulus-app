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
        files.addAll(got.where((f) => !f.file.isLog));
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
        final items = [...?snap.data?.where((f) => !f.isLog)]..sort((a, b) => a.dir == b.dir ? a.name.toLowerCase().compareTo(b.name.toLowerCase()) : (a.dir ? -1 : 1));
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

class SkillsPage extends StatefulWidget {
  const SkillsPage({super.key, required this.session});

  final AgentSession session;

  @override
  State<SkillsPage> createState() => _SkillsPageState();
}

class _SkillsPageState extends State<SkillsPage> {
  final nameController = TextEditingController();
  final contentController = TextEditingController();
  List<NamedItem>? items;
  String? error;
  bool loading = true;
  bool loadingContent = false;
  bool saving = false;
  String? editing;
  String? editorError;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    nameController.dispose();
    contentController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final got = await widget.session.api.skills();
      if (!mounted) return;
      setState(() {
        items = got;
        loading = false;
      });
    } catch (exc) {
      if (mounted) {
        setState(() {
          error = '$exc';
          loading = false;
        });
      }
    }
  }

  Future<void> open(NamedItem item) async {
    nameController.text = item.name;
    contentController.clear();
    setState(() {
      editing = item.name;
      loadingContent = true;
      editorError = null;
    });
    try {
      final text = await widget.session.api.skill(item.name);
      if (!mounted) return;
      contentController.text = text;
      setState(() => loadingContent = false);
    } catch (exc) {
      if (mounted) {
        setState(() {
          loadingContent = false;
          editorError = '$exc';
        });
      }
    }
  }

  void create() {
    nameController.clear();
    contentController.text = '---\nname: \ndescription: \n---\n\n';
    setState(() {
      editing = '';
      loadingContent = false;
      editorError = null;
    });
  }

  Future<void> save() async {
    final name = nameController.text.trim();
    if (name.isEmpty) {
      setState(() => editorError = context.l.skillName);
      return;
    }
    setState(() {
      saving = true;
      editorError = null;
    });
    try {
      await widget.session.api.saveSkill(name, contentController.text);
      if (!mounted) return;
      setState(() {
        editing = null;
        saving = false;
      });
      await load();
    } catch (exc) {
      if (mounted) {
        setState(() {
          saving = false;
          editorError = '$exc';
        });
      }
    }
  }

  Future<void> remove() async {
    final name = nameController.text.trim();
    setState(() {
      saving = true;
      editorError = null;
    });
    try {
      await widget.session.api.deleteSkill(name);
      if (!mounted) return;
      setState(() {
        editing = null;
        saving = false;
      });
      await load();
    } catch (exc) {
      if (mounted) {
        setState(() {
          saving = false;
          editorError = '$exc';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final t = context.tokens;
    final current = editing;
    if (current != null) {
      final creating = current.isEmpty;
      return ListView(
        padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: saving ? null : () => setState(() => editing = null),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: Text(l.navSkills),
            ),
          ),
          const SizedBox(height: 4),
          PageTitle(creating ? l.newSkill : current, lede: l.skillsLede),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('skill-name'),
                  controller: nameController,
                  enabled: creating,
                  decoration: InputDecoration(labelText: l.skillName),
                ),
                const SizedBox(height: 12),
                if (loadingContent)
                  const LoadingNote()
                else
                  TextField(
                    key: const Key('skill-content'),
                    controller: contentController,
                    minLines: 12,
                    maxLines: 24,
                    style: context.mono.copyWith(fontSize: 13, color: t.text),
                    decoration: InputDecoration(labelText: l.skillContent, alignLabelWithHint: true),
                  ),
                if (editorError != null) Padding(padding: const EdgeInsets.only(top: 10), child: ErrorNote(editorError!)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    FilledButton(onPressed: saving || loadingContent ? null : save, child: Text(l.save)),
                    if (!creating) ...[
                      const SizedBox(width: 8),
                      TextButton(onPressed: saving || loadingContent ? null : remove, child: Text(l.delete)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }
    final list = items ?? const <NamedItem>[];
    return ListView(
      key: ValueKey('${widget.session.agent.id}:skills'),
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: PageTitle(l.navSkills, lede: l.skillsLede)),
            OutlinedButton(onPressed: create, child: Text(l.newSkill)),
          ],
        ),
        const SizedBox(height: 14),
        if (loading) const LoadingNote(),
        if (error != null) ErrorNote(error!, onRetry: load),
        if (!loading && error == null && list.isEmpty) EmptyNote(l.emptyList),
        for (final item in list) ItemRow(name: item.name, description: item.description, onTap: () => open(item)),
      ],
    );
  }
}
