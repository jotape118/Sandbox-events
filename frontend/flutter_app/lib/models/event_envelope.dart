class EventEnvelope {
  final String eventId;
  final String simulationId;
  final int seq;
  final String type;
  final int schemaVersion;
  final String occurredAt; // ISO string
  final int simTimeMs;
  final String? correlationId;
  final String? causationId;
  final Map<String, dynamic> payload;

  EventEnvelope({
    required this.eventId,
    required this.simulationId,
    required this.seq,
    required this.type,
    required this.schemaVersion,
    required this.occurredAt,
    required this.simTimeMs,
    required this.correlationId,
    required this.causationId,
    required this.payload,
  });

  factory EventEnvelope.fromJson(Map<String, dynamic> json) {
    return EventEnvelope(
      eventId: json['eventId'].toString(),
      simulationId: json['simulationId'].toString(),
      seq: (json['seq'] ?? 0) as int,
      type: json['type'].toString(),
      schemaVersion: (json['schemaVersion'] ?? 1) as int,
      occurredAt: json['occurredAt'].toString(),
      simTimeMs: (json['simTimeMs'] ?? 0) as int,
      correlationId: json['correlationId']?.toString(),
      causationId: json['causationId']?.toString(),
      payload: (json['payload'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }
}
