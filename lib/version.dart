/// The app's version, as the release build sets it (`--dart-define=FAMULUS_APP_VERSION=…`); a local build is "dev".
const appVersion = String.fromEnvironment('FAMULUS_APP_VERSION', defaultValue: 'dev');
