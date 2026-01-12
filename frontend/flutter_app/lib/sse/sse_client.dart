import 'sse_event.dart';

import 'sse_client_stub.dart'
  if (dart.library.html) 'sse_client_web.dart'
  if (dart.library.io) 'sse_client_io.dart';

abstract class SseClient {
  Stream<SseEvent> get stream;
  Future<void> close();
}

SseClient createSseClient(Uri url) => createSseClientImpl(url);