// ignore: avoid_web_libraries_in_flutter
import 'dart:async';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

import 'sse_client.dart';
import 'sse_event.dart';

SseClient createSseClientImpl(Uri url) => _WebSseClient(url);

class _WebSseClient implements SseClient {
  final html.EventSource _es;
  final StreamController<SseEvent> _ctrl = StreamController.broadcast();

  _WebSseClient(Uri url) : _es = html.EventSource(url.toString()) {
    // OJO: tu backend manda "event: hello" y "event: event"
    _listenNamed('hello');
    _listenNamed('event');

    // Si algún día mandas "event:" vacío (message)
    _es.onMessage.listen((e) {
      final msg = e as html.MessageEvent;
      _ctrl.add(SseEvent(event: 'message', id: null, data: _asString(msg.data)));
    });

    // ✅ así es en Dart (no es es.onerror = ...)
    _es.onError.listen((e) {
      _ctrl.addError(e);
    });
  }

  void _listenNamed(String name) {
    _es.addEventListener(name, (html.Event e) {
      final msg = e as html.MessageEvent;
      _ctrl.add(SseEvent(event: name, id: null, data: _asString(msg.data)));
    });
  }

  String _asString(Object? data) {
    if (data == null) return '';
    if (data is String) return data;
    return data.toString();
  }

  @override
  Stream<SseEvent> get stream => _ctrl.stream;

  @override
  Future<void> close() async {
    _es.close();
    await _ctrl.close();
  }
}
