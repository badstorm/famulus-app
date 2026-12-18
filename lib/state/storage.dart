// Where the app keeps its things: the agent list and the settings as JSON files in the app's support folder, the
// tokens in the OS secure store (Keychain, Credential Manager, libsecret), never in a file.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

abstract class AppStorage {
  Future<Map<String, dynamic>> read(String name);
  Future<void> write(String name, Map<String, dynamic> value);
}

abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FileStorage implements AppStorage {
  FileStorage(this.dir);

  final Directory dir;

  static Future<FileStorage> standard() async => FileStorage(await getApplicationSupportDirectory());

  File _file(String name) => File('${dir.path}${Platform.pathSeparator}$name.json');

  @override
  Future<Map<String, dynamic>> read(String name) async {
    final file = _file(name);
    if (!await file.exists()) return {};
    try {
      final v = jsonDecode(await file.readAsString());
      return v is Map<String, dynamic> ? v : {};
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> write(String name, Map<String, dynamic> value) async {
    await dir.create(recursive: true);
    final file = _file(name);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(value));
    await tmp.rename(file.path);
  }
}

class SecureSecrets implements SecretStore {
  const SecureSecrets();

  static const _store = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _store.read(key: key);

  @override
  Future<void> write(String key, String value) => _store.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _store.delete(key: key);
}

class MemoryStorage implements AppStorage {
  final Map<String, Map<String, dynamic>> files = {};

  @override
  Future<Map<String, dynamic>> read(String name) async => jsonDecode(jsonEncode(files[name] ?? {})) as Map<String, dynamic>;

  @override
  Future<void> write(String name, Map<String, dynamic> value) async => files[name] = jsonDecode(jsonEncode(value)) as Map<String, dynamic>;
}

class MemorySecrets implements SecretStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}
