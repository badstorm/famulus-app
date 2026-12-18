// Saving a file of the agent on this computer: the system's save dialog, then a way to open it.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../state/agent.dart';
import 'common.dart';

Future<void> saveFile(BuildContext context, AgentSession session, int workspaceId, WorkspaceFile file) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = context.l;
  try {
    final location = await getSaveLocation(suggestedName: file.name);
    if (location == null) return;
    final bytes = await session.api.download(workspaceId, file.path);
    final saved = File(location.path);
    await saved.writeAsBytes(bytes, flush: true);
    messenger.showSnackBar(SnackBar(
      content: Text(l.savedAs(saved.path)),
      action: SnackBarAction(label: l.open, onPressed: () => openLocally(saved.path)),
    ));
  } catch (exc) {
    messenger.showSnackBar(SnackBar(content: Text('$exc')));
  }
}

/// Opens a file with the program the system gives it.
Future<void> openLocally(String path) async {
  try {
    if (Platform.isMacOS) {
      await Process.run('open', [path]);
    } else if (Platform.isWindows) {
      await Process.run('explorer', [path]);
    } else {
      await Process.run('xdg-open', [path]);
    }
  } catch (_) {}
}
