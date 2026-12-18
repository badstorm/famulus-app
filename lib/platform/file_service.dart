// Picking attachments and delivering the files of a run: desktop dialogs and system app, or a mobile temp file and
// share sheet. The UI only calls this interface.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../api/models.dart';

class SavedFile {
  const SavedFile({required this.label, this.path, this.canOpen = false, this.shared = false});

  /// What the snackbar shows: the path on desktop, the file name on mobile.
  final String label;
  final String? path;
  final bool canOpen;
  final bool shared;
}

abstract class FileService {
  Future<List<Attachment>> pickAttachments();

  /// Asks where to save (desktop) or loads the bytes and shares them (mobile); null when the owner cancels.
  Future<SavedFile?> save({required String suggestedName, required Future<List<int>> Function() load});

  Future<void> open(SavedFile file);
}

Future<List<Attachment>> _pickWithSelector() async {
  final picked = await openFiles();
  final added = <Attachment>[];
  for (final f in picked) {
    added.add(Attachment(name: f.name, bytes: await f.readAsBytes(), mimeType: f.mimeType));
  }
  return added;
}

class DesktopFileService implements FileService {
  const DesktopFileService();

  @override
  Future<List<Attachment>> pickAttachments() => _pickWithSelector();

  @override
  Future<SavedFile?> save({required String suggestedName, required Future<List<int>> Function() load}) async {
    final location = await getSaveLocation(suggestedName: suggestedName);
    if (location == null) return null;
    final bytes = await load();
    final file = File(location.path);
    await file.writeAsBytes(bytes, flush: true);
    return SavedFile(label: file.path, path: file.path, canOpen: true);
  }

  @override
  Future<void> open(SavedFile file) async {
    final path = file.path;
    if (path == null) return;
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
}

class MobileFileService implements FileService {
  const MobileFileService();

  @override
  Future<List<Attachment>> pickAttachments() => _pickWithSelector();

  @override
  Future<SavedFile?> save({required String suggestedName, required Future<List<int>> Function() load}) async {
    final bytes = await load();
    final dir = await getTemporaryDirectory();
    final name = suggestedName.replaceAll(RegExp(r'[/\\]'), '_');
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, name: name)]));
    return SavedFile(label: name, path: file.path, shared: true);
  }

  @override
  Future<void> open(SavedFile file) async {}
}
