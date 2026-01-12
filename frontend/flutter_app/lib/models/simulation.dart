class Simulation {
  final String id;
  final String status;
  final int tick;
  final int tickMs;
  final int simTimeMs;
  final int lastSeq;

  Simulation({
    required this.id,
    required this.status,
    required this.tick,
    required this.tickMs,
    required this.simTimeMs,
    required this.lastSeq,
  });

  factory Simulation.fromJson(Map<String, dynamic> json) {
    return Simulation(
      id: json['id'] as String,
      status: (json['status'] ?? 'UNKNOWN').toString(),
      tick: (json['tick'] ?? 0) as int,
      tickMs: (json['tickMs'] ?? json['tick_ms'] ?? 0) as int,
      simTimeMs: (json['simTimeMs'] ?? json['sim_time_ms'] ?? 0) as int,
      lastSeq: (json['lastSeq'] ?? json['last_seq'] ?? 0) as int,
    );
  }
}
