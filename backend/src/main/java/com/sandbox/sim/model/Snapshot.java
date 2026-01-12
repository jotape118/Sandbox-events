package com.sandbox.sim.model;

import java.util.Map;

public record Snapshot(
    SimulationStatus status,
    long tick,
    long tickMs,
    long simTimeMs,
    long lastSeq,
    Map<String, Object> world
) {}
