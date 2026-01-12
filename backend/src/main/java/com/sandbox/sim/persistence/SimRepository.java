package com.sandbox.sim.persistence;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sandbox.sim.model.EventEnvelope;
import com.sandbox.sim.model.SimulationStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.*;

@Repository
public class SimRepository {

  private final JdbcTemplate jdbc;
  private final ObjectMapper om;

  public SimRepository(JdbcTemplate jdbc, ObjectMapper om) {
    this.jdbc = jdbc;
    this.om = om;
  }

  // ---------- sims ----------

  public void insertSimulation(UUID id, SimulationStatus status, long tick, long tickMs, long simTimeMs, long lastSeq) {
    jdbc.update("""
      insert into simulations(id, status, tick, tick_ms, sim_time_ms, last_seq)
      values (?, ?, ?, ?, ?, ?)
    """, id, status.name(), tick, tickMs, simTimeMs, lastSeq);

    // world inicial
    jdbc.update("""
      insert into world_state(simulation_id, last_seq, world)
      values (?, 0, '{"agents":{}}'::jsonb)
    """, id);
  }

  public void updateSimulation(UUID id, SimulationStatus status, long tick, long tickMs, long simTimeMs, long lastSeq) {
    jdbc.update("""
      update simulations
      set status=?, tick=?, tick_ms=?, sim_time_ms=?, last_seq=?, updated_at=now()
      where id=?
    """, status.name(), tick, tickMs, simTimeMs, lastSeq, id);
  }

  public List<Map<String, Object>> listSimulations() {
    return jdbc.queryForList("""
      select id::text as id, status, tick, tick_ms, sim_time_ms, last_seq
      from simulations
      order by updated_at desc
    """);
  }

  public Optional<Map<String, Object>> getSimulation(UUID id) {
    var rows = jdbc.queryForList("""
      select id::text as id, status, tick, tick_ms, sim_time_ms, last_seq
      from simulations
      where id=?
    """, id);
    return rows.isEmpty() ? Optional.empty() : Optional.of(rows.get(0));
  }

  // ---------- world ----------

  public void upsertWorld(UUID simId, long lastSeq, Map<String, Object> world) {
    try {
      String json = om.writeValueAsString(world);
      jdbc.update("""
        insert into world_state(simulation_id, last_seq, world)
        values (?, ?, ?::jsonb)
        on conflict (simulation_id) do update
          set last_seq=excluded.last_seq, world=excluded.world, updated_at=now()
      """, simId, lastSeq, json);
    } catch (Exception e) {
      throw new RuntimeException("Failed to serialize world", e);
    }
  }

  public Map<String, Object> loadWorld(UUID simId) {
    var rows = jdbc.queryForList("""
      select world::text as world
      from world_state
      where simulation_id=?
    """, simId);

    if (rows.isEmpty()) {
      return Map.of("agents", Map.of());
    }

    String worldJson = String.valueOf(rows.get(0).get("world"));
    try {
      return om.readValue(worldJson, new TypeReference<Map<String, Object>>() {});
    } catch (Exception e) {
      throw new RuntimeException("Failed to parse world JSON", e);
    }
  }

  // ---------- events ----------

  public void insertEvent(
      UUID simId,
      long seq,
      UUID eventId,
      String type,
      int schemaVersion,
      Instant occurredAt,
      long simTimeMs,
      UUID correlationId,
      UUID causationId,
      Map<String, Object> payload
  ) {
    try {
      String payloadJson = om.writeValueAsString(payload);
      jdbc.update("""
        insert into event_log(simulation_id, seq, event_id, type, schema_version, occurred_at, sim_time_ms,
                              correlation_id, causation_id, payload)
        values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?::jsonb)
      """, simId, seq, eventId, type, schemaVersion, Timestamp.from(occurredAt), simTimeMs,
          correlationId, causationId, payloadJson);
    } catch (Exception e) {
      throw new RuntimeException("Failed to serialize payload", e);
    }
  }

  public List<EventEnvelope> eventsAfter(UUID simId, long afterSeq, int limit) {
    var rows = jdbc.queryForList("""
      select seq,
             event_id::text as event_id,
             type,
             schema_version,
             occurred_at,
             sim_time_ms,
             correlation_id::text as correlation_id,
             causation_id::text as causation_id,
             payload::text as payload
      from event_log
      where simulation_id=? and seq > ?
      order by seq asc
      limit ?
    """, simId, afterSeq, limit);

    List<EventEnvelope> out = new ArrayList<>();
    for (var r : rows) {
      try {
        long seq = ((Number) r.get("seq")).longValue();
        UUID eventId = UUID.fromString((String) r.get("event_id"));
        String type = (String) r.get("type");
        int schemaVersion = ((Number) r.get("schema_version")).intValue();
        Instant occurredAt = ((Timestamp) r.get("occurred_at")).toInstant();
        long simTimeMs = ((Number) r.get("sim_time_ms")).longValue();

        UUID correlationId = null;
        UUID causationId = null;
        if (r.get("correlation_id") != null) correlationId = UUID.fromString((String) r.get("correlation_id"));
        if (r.get("causation_id") != null) causationId = UUID.fromString((String) r.get("causation_id"));

        String payloadJson = (String) r.get("payload");
        Map<String, Object> payload = om.readValue(payloadJson, new TypeReference<Map<String, Object>>() {});

        out.add(new EventEnvelope(
            eventId,
            simId,
            seq,
            type,
            schemaVersion,
            occurredAt,
            simTimeMs,
            correlationId,
            causationId,
            payload
        ));
      } catch (Exception e) {
        throw new RuntimeException("Failed to map event row", e);
      }
    }
    return out;
  }

  // ---------- idempotencia durable ----------

  /** @return true si lo insertó (comando nuevo), false si ya existía */
  public boolean tryMarkCommandProcessed(UUID simId, UUID commandId) {
    int n = jdbc.update("""
      insert into processed_commands(simulation_id, command_id)
      values (?, ?)
      on conflict do nothing
    """, simId, commandId);
    return n == 1;
  }

  public void clearEvents(UUID simId) {
    jdbc.update("delete from event_log where simulation_id=?", simId);
    jdbc.update("delete from processed_commands where simulation_id=?", simId);
  }
}
