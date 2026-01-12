class SimModel {
  final String id;
  final String status;
  final int tick;
  final int tickMs;
  final int simTimeMs;
  final int lastSeq;

  SimModel({
    required this.id,
    required this.status,
    required this.tick,
    required this.tickMs,
    required this.simTimeMs,
    required this.lastSeq,
  });

  factory SimModel.fromJson(Map<String, dynamic> json) {
    int asInt(dynamic v, [int def = 0]) {
      if (v is num) return v.toInt();
      return int.tryParse('$v') ?? def;
    }

    return SimModel(
      id: (json['id'] ?? '').toString(),
      status: (json['status'] ?? 'UNKNOWN').toString(),
      tick: asInt(json['tick']),
      tickMs: asInt(json['tickMs'] ?? json['tick_ms']),
      simTimeMs: asInt(json['simTimeMs'] ?? json['sim_time_ms']),
      lastSeq: asInt(json['lastSeq'] ?? json['last_seq']),
    );
  }
}
