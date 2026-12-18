// The OS secure store: desktop keychain/credential store or the mobile Keychain/EncryptedSharedPreferences.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../state/storage.dart';

class DesktopSecrets implements SecretStore {
  const DesktopSecrets();

  // On macOS the login keychain, not the data-protection one: that needs a signed app with a keychain group.
  static const _store = FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false));

  @override
  Future<String?> read(String key) => _store.read(key: key);

  @override
  Future<void> write(String key, String value) => _store.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _store.delete(key: key);
}

class MobileSecrets implements SecretStore {
  const MobileSecrets();

  static const _store = FlutterSecureStorage(
    aOptions: AndroidOptions(),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  @override
  Future<String?> read(String key) => _store.read(key: key);

  @override
  Future<void> write(String key, String value) => _store.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _store.delete(key: key);
}
