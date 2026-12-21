import 'dart:async';
import 'dart:convert';

/// One server-sent event: the Local Model Gateway's `progress` and `error`
/// events, each carrying JSON data.
class SseEvent {
  const SseEvent(this.event, this.data);

  /// The `event:` field; `message` when the event names none.
  final String event;

  /// The `data:` lines, joined by newlines.
  final String data;

  @override
  String toString() => 'SseEvent($event, $data)';
}

/// Parses a `text/event-stream` body into events, following the HTML
/// specification's rules: fields until a blank line, `data:` lines joined,
/// `:` comments ignored. Cancelling the subscription cancels [bytes] at once,
/// so a pull stops when its subscription is cancelled.
Stream<SseEvent> parseSse(Stream<List<int>> bytes) {
  var event = '';
  final data = <String>[];
  return const LineSplitter()
      .bind(utf8.decoder.bind(bytes))
      .transform(
        StreamTransformer<String, SseEvent>.fromHandlers(
          handleData: (line, sink) {
            if (line.isEmpty) {
              if (data.isNotEmpty) sink.add(SseEvent(event.isEmpty ? 'message' : event, data.join('\n')));
              event = '';
              data.clear();
              return;
            }
            if (line.startsWith(':')) return;
            final colon = line.indexOf(':');
            final field = colon < 0 ? line : line.substring(0, colon);
            var value = colon < 0 ? '' : line.substring(colon + 1);
            if (value.startsWith(' ')) value = value.substring(1);
            switch (field) {
              case 'event':
                event = value;
              case 'data':
                data.add(value);
            }
          },
        ),
      );
}
