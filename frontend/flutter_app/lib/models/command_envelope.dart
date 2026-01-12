class CommandEnvelope {
  final String commandId;
  final String? correlationId;
  final int schemaVersion; // IMPORTANT: manda 1 siempre para evitar cagadas con int null
  final String type;
  final Map<String, dynamic> payload;

  CommandEnvelope({
    required this.commandId,
    required this.type,
    required this.payload,
    this.correlationId,
    this.schemaVersion = 1,
  });

  Map<String, dynamic> toJson() => {
        'commandId': commandId,
        'correlationId': correlationId,
        'schemaVersion': schemaVersion,
        'type': type,
        'payload': payload,
      };
}
