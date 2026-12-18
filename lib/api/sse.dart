// Server-sent events, as GET /api/v1/events sends them: `event:` and `data:` lines, a blank line ends an event,
// lines starting with ':' are comments (the server's pings).
import 'dart:async';
import 'dart:convert';

class ServerEvent {
  const ServerEvent(this.name, this.data);

  final String name;
  final String data;

  /// The data as JSON, or null when it is not.
  Map<String, dynamic>? get json {
    try {
      final v = jsonDecode(data);
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null;
    }
  }
}

/// Turns the lines of an event stream into events.
class SseParser extends StreamTransformerBase<String, ServerEvent> {
  const SseParser();

  @override
  Stream<ServerEvent> bind(Stream<String> lines) async* {
    var name = 'message';
    final data = <String>[];
    await for (final line in lines) {
      if (line.isEmpty) {
        if (data.isNotEmpty) yield ServerEvent(name, data.join('\n'));
        name = 'message';
        data.clear();
        continue;
      }
      if (line.startsWith(':')) continue;
      final colon = line.indexOf(':');
      final field = colon < 0 ? line : line.substring(0, colon);
      var value = colon < 0 ? '' : line.substring(colon + 1);
      if (value.startsWith(' ')) value = value.substring(1);
      if (field == 'event') name = value;
      if (field == 'data') data.add(value);
    }
  }
}

/// The events in a byte stream (an HTTP response body).
Stream<ServerEvent> parseEventStream(Stream<List<int>> bytes) =>
    utf8.decoder.bind(bytes).transform(const LineSplitter()).transform(const SseParser());
