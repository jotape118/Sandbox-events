class SseEvent {
  final String event;
  final String? id;
  final String data;

  SseEvent({required this.event, this.id, required this.data});

  @override
  String toString() => 'SseEvent(event=$event, id=$id, data=$data)';
}
