package com.sandbox.sim.model;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

public record EventEnvelope(
    UUID eventId,
    UUID simulationId,
    long seq,
    String type,
    int schemaVersion,
    Instant occurredAt,
    long simTimeMs,
    UUID correlationId,
    UUID causationId,
    Map<String, Object> payload
) {}
