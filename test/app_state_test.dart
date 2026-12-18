import 'package:famulus_app/state/app_state.dart';
import 'package:famulus_app/state/storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_api.dart';

void main() {
  late FakeAgent anubi;
  late FakeAgent minerva;
  late FakeConnector connector;
  late MemoryStorage storage;
  late MemorySecrets secrets;

  AppState newState() => AppState(storage: storage, secrets: secrets, connector: connector, deviceName: 'test');

  setUp(() {
    anubi = FakeAgent(id: 'KEY-A', name: 'Anubi', requests: [approval(1, 1, 'Send the reply')]);
    minerva = FakeAgent(id: 'KEY-M', name: 'Minerva');
    connector = FakeConnector([anubi, minerva]);
    storage = MemoryStorage();
    secrets = MemorySecrets();
  });

  test('an agent is added with its password; the token goes to the secret store, not the file', () async {
    final app = newState();
    await app.load();
    final d = await app.addAgent('anubi.test', anubi.password);
    expect(d.id, 'KEY-A');
    expect(app.current!.agent.name, 'Anubi');
    expect(secrets.values.values.single, startsWith('fam_'));
    expect(storage.files['agents'].toString(), isNot(contains('fam_')));
    app.dispose();
  });

  test('the same agent cannot be added twice, and the extra token is revoked', () async {
    final app = newState();
    await app.load();
    await app.addAgent('http://anubi.test', anubi.password);
    await expectLater(
      app.addAgent('http://anubi.test/', anubi.password),
      throwsA(isA<AddAgentFailure>().having((f) => f.reason, 'reason', AddAgentError.alreadyAdded)),
    );
    expect(anubi.revoked, [2]);
    expect(app.sessions, hasLength(1));
    app.dispose();
  });

  test('a wrong password and an unknown address say why', () async {
    final app = newState();
    await app.load();
    await expectLater(app.addAgent('anubi.test', 'nope'),
        throwsA(isA<AddAgentFailure>().having((f) => f.reason, 'reason', AddAgentError.wrongPassword)));
    await expectLater(app.addAgent('nobody.test', 'x'),
        throwsA(isA<AddAgentFailure>().having((f) => f.reason, 'reason', AddAgentError.unreachable)));
    app.dispose();
  });

  test('the agent and the settings come back on the next start; requests elsewhere are counted', () async {
    final first = newState();
    await first.load();
    await first.addAgent('anubi.test', anubi.password);
    await first.addAgent('minerva.test', minerva.password);
    await first.setSettings(const AppSettings(language: 'it', theme: 'light'));
    first.dispose();

    final app = newState();
    await app.load();
    await Future<void>.delayed(Duration.zero);
    expect(app.sessions.map((s) => s.agent.name), ['Anubi', 'Minerva']);
    expect(app.current!.agent.name, 'Minerva');
    expect(app.settings.language, 'it');
    expect(app.pendingElsewhere, 1);
    app.select('KEY-A');
    expect(app.pendingElsewhere, 0);
    app.dispose();
  });

  test('removing an agent revokes its token and forgets it', () async {
    final app = newState();
    await app.load();
    await app.addAgent('anubi.test', anubi.password);
    await app.removeAgent('KEY-A');
    expect(anubi.revoked, [1]);
    expect(secrets.values, isEmpty);
    expect(app.current, isNull);
    app.dispose();
  });
}
