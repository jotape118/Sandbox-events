package com.sandbox.sim.model;

import java.util.Map;
import java.util.UUID;

public record CommandEnvelope(
    UUID commandId,
    UUID correlationId,
    String type,
    Integer schemaVersion,
    Map<String, Object> payload
) {
  public CommandEnvelope {
    if (commandId == null) throw new IllegalArgumentException("commandId is required");
    if (type == null || type.isBlank()) throw new IllegalArgumentException("type is required");

    if (schemaVersion == null) schemaVersion = 1;
    if (payload == null) payload = Map.of();

    // útil: si no mandan correlationId, lo igualamos al commandId
    if (correlationId == null) correlationId = commandId;
  }
}
