import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'sse_client.dart';
import 'sse_event.dart';

SseClient createSseClientImpl(Uri url) => _IoSseClient(url);

class _IoSseClient implements SseClient {
  final HttpClient _client = HttpClient();
  final StreamController<SseEvent> _ctrl = StreamController.broadcast();

  HttpClientRequest? _req;
  HttpClientResponse? _resp;

  _IoSseClient(Uri url) {
    _connect(url);
  }

  Future<void> _connect(Uri url) async {
    try {
      _req = await _client.getUrl(url);
      _req!.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      _req!.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      _req!.headers.set(HttpHeaders.connectionHeader, 'keep-alive');

      _resp = await _req!.close();

      String? eventName;
      String? id;
      final dataLines = <String>[];

      await for (final line in _resp!
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        if (line.isEmpty) {
          if (eventName != null || dataLines.isNotEmpty) {
            _ctrl.add(SseEvent(
              event: eventName ?? 'message',
              id: id,
              data: dataLines.join('\n'),
            ));
          }
          eventName = null;
          id = null;
          dataLines.clear();
          continue;
        }

        if (line.startsWith(':')) continue; // comment line

        final idx = line.indexOf(':');
        final field = (idx == -1) ? line : line.substring(0, idx);
        var value = (idx == -1) ? '' : line.substring(idx + 1);
        if (value.startsWith(' ')) value = value.substring(1);

        switch (field) {
          case 'event':
            eventName = value;
            break;
          case 'id':
            id = value;
            break;
          case 'data':
            dataLines.add(value);
            break;
        }
      }
    } catch (e) {
      _ctrl.addError(e);
    }
  }

  @override
  Stream<SseEvent> get stream => _ctrl.stream;

  @override
  Future<void> close() async {
    try {
      // ✅ detachSocket() es Future<Socket>
      if (_resp != null) {
        try {
          final socket = await _resp!.detachSocket();
          socket.destroy();
        } catch (_) {
          // si ya estaba cerrado, no pasa nada
        }
      }
    } catch (_) {}

    _client.close(force: true);

    if (!_ctrl.isClosed) {
      await _ctrl.close();
    }
  }
}
