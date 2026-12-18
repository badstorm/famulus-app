// The system notifications: what an agent asks of the owner, and the end of the work they gave it, while the app
// is not the window in front.
abstract class Notifier {
  Future<void> init(void Function(String payload) onOpen);
  Future<void> show(int id, String title, String body, String payload);
}

/// No notifications: in tests, and where the system has none.
class SilentNotifier implements Notifier {
  @override
  Future<void> init(void Function(String payload) onOpen) async {}

  @override
  Future<void> show(int id, String title, String body, String payload) async {}
}
