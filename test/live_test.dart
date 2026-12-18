// Against a real agent, only when asked: FAMULUS_URL and FAMULUS_PASSWORD_FILE (a file holding the owner's password).
// The token it gets is revoked at the end.
import 'dart:io';

import 'package:famulus_app/api/client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final url = Platform.environment['FAMULUS_URL'];
  final passwordFile = Platform.environment['FAMULUS_PASSWORD_FILE'];
  final skip = url == null || passwordFile == null ? 'set FAMULUS_URL and FAMULUS_PASSWORD_FILE to run it' : false;

  test('a real agent: token, status, runs, requests, live events', () async {
    final connector = HttpConnector();
    final grant = await connector.requestToken(url!, File(passwordFile!).readAsStringSync().trim(), 'famulus-app live test');
    final api = connector.open(url, grant.token);
    try {
      final status = await api.status();
      expect(status.instanceId, hasLength(43));
      final runs = await api.runs(limit: 5);
      final requests = await api.requests();
      final workspaces = await api.workspaces();
      final skills = await api.skills();
      // ignore: avoid_print
      print('${status.name} (${status.owner}) ${status.version} · ${status.model} · modules: '
          '${status.modules.map((m) => '${m.name}=${m.state}').join(', ')} · runs: ${runs.length} · open requests: '
          '${requests.length} · workspaces: ${workspaces.length} · skills: ${skills.length}');
      if (runs.isNotEmpty) {
        final events = await api.runEvents(runs.first.id);
        final run = await api.run(runs.first.id);
        // ignore: avoid_print
        print('run ${run.id} "${run.headline}" ${run.status.name}, ${events.length} events, wrote ${run.written.length} files '
            '(summary: ${runs.first.writtenCount}), ${run.children.length} follow-ups');
      }
      final files = await api.recentFiles(limit: 5);
      // ignore: avoid_print
      print('recent files: ${files.map((f) => '${f.workspace.name}/${f.file.path}').join(', ')}');
      if (workspaces.isNotEmpty) {
        final top = await api.folder(workspaces.first.id, '');
        // ignore: avoid_print
        print('${workspaces.first.name}: ${top.map((e) => e.dir ? '${e.name}/' : e.name).join(', ')}');
      }
      if (files.isNotEmpty) {
        final bytes = await api.download(files.first.workspace.id, files.first.file.path);
        expect(bytes.length, files.first.file.size);
      }
      // The event stream opens; nothing may happen in two seconds, which is fine.
      final sub = api.events().listen((_) {});
      await Future<void>.delayed(const Duration(seconds: 2));
      await sub.cancel();
    } finally {
      await api.revokeToken(grant.id);
      api.close();
    }
  }, skip: skip, timeout: const Timeout(Duration(seconds: 60)));
}
