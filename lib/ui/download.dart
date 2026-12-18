// Saving a file of the agent: the platform file service (save dialog + open, or share sheet on mobile).
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../state/agent.dart';
import 'common.dart';

Future<void> saveFile(BuildContext context, AgentSession session, int workspaceId, WorkspaceFile file) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = context.l;
  final files = AppScope.of(context).files;
  try {
    final saved = await files.save(
      suggestedName: file.name,
      load: () => session.api.download(workspaceId, file.path),
    );
    if (saved == null) return;
    messenger.showSnackBar(SnackBar(
      content: Text(saved.shared ? l.sharedAs(saved.label) : l.savedAs(saved.label)),
      action: saved.canOpen ? SnackBarAction(label: l.open, onPressed: () => files.open(saved)) : null,
    ));
  } catch (exc) {
    messenger.showSnackBar(SnackBar(content: Text('$exc')));
  }
}
