package com.sandbox.sim.runtime;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.sandbox.sim.config.SimProperties;
import com.sandbox.sim.model.CommandEnvelope;
import com.sandbox.sim.model.EventEnvelope;
import com.sandbox.sim.model.SimulationStatus;
import com.sandbox.sim.model.Snapshot;
import com.sandbox.sim.persistence.SimRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.locks.ReentrantLock;

@Component
public class InMemorySimRuntime {

  private static final Logger log = LoggerFactory.getLogger(InMemorySimRuntime.class);

  public static class SimState {
    public final UUID id;

    public SimulationStatus status = SimulationStatus.CREATED;

    public long tick = 0;
    public long tickMs;
    public long simTimeMs = 0;

    public long lastSeq = 0;

    // Mundo MVP: agents { agentId -> {x,y,alive,auto} }
    public final Map<String, Map<String, Object>> agents = new ConcurrentHashMap<>();

    public final List<SseEmitter> emitters = new CopyOnWriteArrayList<>();

    // Concurrencia por simulación
    public final ReentrantLock lock = new ReentrantLock();

    // scheduling
    public long nextTickAtMs = 0;

    public SimState(UUID id) {
      this.id = id;
    }
  }

  private final Map<UUID, SimState> sims = new ConcurrentHashMap<>();
  private final SimProperties props;
  private final SimRepository repo;
  @SuppressWarnings("unused")
  private final ObjectMapper om;

  public InMemorySimRuntime(SimProperties props, SimRepository repo, ObjectMapper om) {
    this.props = props;
    this.repo = repo;
    this.om = om;
  }

  // ========= world helpers (FUERA de submitCommand) =========

  private int wrap(int v, int max) {
    if (max <= 0) return 0;
    int r = v % max;
    return (r < 0) ? r + max : r;
  }

  private int clamp(int v, int min, int max) {
    return Math.max(min, Math.min(max, v));
  }

  private int clampX(int x) { return clamp(x, 0, props.getWorldW() - 1); }
  private int clampY(int y) { return clamp(y, 0, props.getWorldH() - 1); }

  // ---------- bootstrap (rehidratación) ----------
  @EventListener(ApplicationReadyEvent.class)
  public void onReady() {
    try {
      rehydrateFromDb();
      log.info("Rehydration OK. sims in memory: {}", sims.size());
    } catch (Exception e) {
      log.warn("Rehydration skipped/failed (server will still start). Cause: {}", e.getMessage());
      log.debug("Rehydration error", e);
    }
  }

  private void rehydrateFromDb() {
    for (Map<String, Object> row : repo.listSimulations()) {
      UUID id = UUID.fromString(String.valueOf(row.get("id")));
      SimulationStatus status = SimulationStatus.valueOf(String.valueOf(row.get("status")));
      long tick = ((Number) row.get("tick")).longValue();
      long tickMs = ((Number) row.get("tick_ms")).longValue();
      long simTimeMs = ((Number) row.get("sim_time_ms")).longValue();
      long lastSeq = ((Number) row.get("last_seq")).longValue();

      SimState s = new SimState(id);
      s.status = status;
      s.tick = tick;
      s.tickMs = tickMs;
      s.simTimeMs = simTimeMs;
      s.lastSeq = lastSeq;

      Map<String, Object> world = repo.loadWorld(id);
      Object agentsObj = world.get("agents");
      if (agentsObj instanceof Map<?, ?> agentsMap) {
        for (var e : agentsMap.entrySet()) {
          String agentId = String.valueOf(e.getKey());
          Object agentVal = e.getValue();
          if (agentVal instanceof Map<?, ?> m) {
            Map<String, Object> agent = new ConcurrentHashMap<>();
            for (var e2 : m.entrySet()) agent.put(String.valueOf(e2.getKey()), e2.getValue());

            // opcional: “normaliza” por si algo quedó fuera
            Object xObj = agent.get("x");
            Object yObj = agent.get("y");
            if (xObj instanceof Number nx) agent.put("x", wrap(nx.intValue(), props.getWorldW()));
            if (yObj instanceof Number ny) agent.put("y", wrap(ny.intValue(), props.getWorldH()));

            s.agents.put(agentId, agent);
          }
        }
      }

      if (s.status == SimulationStatus.RUNNING) {
        s.nextTickAtMs = System.currentTimeMillis() + s.tickMs;
      }

      sims.put(s.id, s);
    }
  }

  // ---------- helpers ----------

  private SimState getSim(UUID id) {
    SimState s = sims.get(id);
    if (s == null) throw new NoSuchElementException("Simulation not found: " + id);
    return s;
  }

  private Map<String, Object> worldForPersist(SimState s) {
    Map<String, Object> world = new HashMap<>();
    world.put("w", props.getWorldW());
    world.put("h", props.getWorldH());
    world.put("agents", s.agents);
    return world;
  }

  private void persistSimLocked(SimState s) {
    repo.updateSimulation(s.id, s.status, s.tick, s.tickMs, s.simTimeMs, s.lastSeq);
    repo.upsertWorld(s.id, s.lastSeq, worldForPersist(s));
  }

  // ---------- public API used by controller ----------

  @Transactional
  public SimState createSim() {
    UUID id = UUID.randomUUID();
    SimState s = new SimState(id);
    s.tickMs = props.getTickMs();
    sims.put(s.id, s);

    repo.insertSimulation(s.id, s.status, s.tick, s.tickMs, s.simTimeMs, s.lastSeq);
    repo.upsertWorld(s.id, s.lastSeq, worldForPersist(s));

    return s;
  }

  public List<Map<String, Object>> listSims() {
    return sims.values().stream()
        .sorted(Comparator.comparing(a -> a.id.toString()))
        .map(s -> Map.<String, Object>of(
            "id", s.id.toString(),
            "status", s.status,
            "tick", s.tick,
            "tickMs", s.tickMs,
            "simTimeMs", s.simTimeMs,
            "lastSeq", s.lastSeq
        ))
        .toList();
  }

  public Map<String, Object> getSimInfo(UUID id) {
    SimState s = getSim(id);
    return Map.of(
        "id", s.id.toString(),
        "status", s.status,
        "tick", s.tick,
        "tickMs", s.tickMs,
        "simTimeMs", s.simTimeMs,
        "lastSeq", s.lastSeq
    );
  }

  public Snapshot snapshot(UUID id) {
    SimState s = getSim(id);
    return new Snapshot(s.status, s.tick, s.tickMs, s.simTimeMs, s.lastSeq, worldForPersist(s));
  }

  public List<EventEnvelope> eventsAfter(UUID id, long afterSeq, int limit) {
    return repo.eventsAfter(id, afterSeq, limit);
  }

  public SseEmitter subscribe(UUID id) {
    SimState s = getSim(id);
    SseEmitter emitter = new SseEmitter(0L);
    s.emitters.add(emitter);

    emitter.onCompletion(() -> s.emitters.remove(emitter));
    emitter.onTimeout(() -> s.emitters.remove(emitter));
    emitter.onError((ex) -> s.emitters.remove(emitter));

    try {
      emitter.send(SseEmitter.event().name("hello").data(Map.of(
        "lastSeq", s.lastSeq,
        "status", s.status,
        "tick", s.tick,
        "simTimeMs", s.simTimeMs,
        "worldW", props.getWorldW(),
        "worldH", props.getWorldH()
      )));
    } catch (Exception ignored) {}

    return emitter;
  }

  // ---------- lifecycle ----------

  @Transactional
  public void start(UUID simId) {
    SimState s = getSim(simId);
    s.lock.lock();
    try {
      if (s.status == SimulationStatus.STOPPED) throw new IllegalStateException("Simulation is STOPPED");
      s.status = SimulationStatus.RUNNING;
      s.nextTickAtMs = System.currentTimeMillis() + s.tickMs;
      persistSimLocked(s);
    } finally {
      s.lock.unlock();
    }
  }

  @Transactional
  public void pause(UUID simId) {
    SimState s = getSim(simId);
    s.lock.lock();
    try {
      if (s.status == SimulationStatus.STOPPED) throw new IllegalStateException("Simulation is STOPPED");
      s.status = SimulationStatus.PAUSED;
      persistSimLocked(s);
    } finally {
      s.lock.unlock();
    }
  }

  @Transactional
  public void stop(UUID simId) {
    SimState s = getSim(simId);
    s.lock.lock();
    try {
      s.status = SimulationStatus.STOPPED;
      persistSimLocked(s);
    } finally {
      s.lock.unlock();
    }
  }

  @Transactional
  public void reset(UUID simId) {
    SimState s = getSim(simId);
    s.lock.lock();
    try {
      if (s.status == SimulationStatus.STOPPED) throw new IllegalStateException("Simulation is STOPPED");
      s.status = SimulationStatus.CREATED;
      s.tick = 0;
      s.simTimeMs = 0;
      s.lastSeq = 0;
      s.agents.clear();
      s.nextTickAtMs = 0;

      repo.clearEvents(s.id);
      persistSimLocked(s);
    } finally {
      s.lock.unlock();
    }
  }

  @Transactional
  public void step(UUID simId, int ticks) {
    if (ticks < 1 || ticks > 10_000) throw new IllegalArgumentException("ticks must be between 1 and 10000");
    SimState s = getSim(simId);

    s.lock.lock();
    try {
      if (s.status == SimulationStatus.STOPPED) throw new IllegalStateException("Simulation is STOPPED");
      advanceTicksLocked(s, ticks, "STEP");
      persistSimLocked(s);
    } finally {
      s.lock.unlock();
    }
  }

  // ---------- commands ----------

  @Transactional
  public EventEnvelope submitCommand(UUID simId, CommandEnvelope cmd) {
    SimState s = getSim(simId);

    s.lock.lock();
    try {
      if (s.status == SimulationStatus.STOPPED) throw new IllegalStateException("Simulation is STOPPED");

      boolean isNew = repo.tryMarkCommandProcessed(s.id, cmd.commandId());
      if (!isNew) {
        return new EventEnvelope(
            UUID.randomUUID(),
            simId,
            s.lastSeq,
            "NoOpDuplicateCommand",
            1,
            Instant.now(),
            s.simTimeMs,
            cmd.correlationId(),
            cmd.commandId(),
            Map.of("commandId", cmd.commandId().toString())
        );
      }

      Map<String, Object> payload = new HashMap<>();

      if ("CreateAgent".equals(cmd.type())) {
        String agentId = String.valueOf(cmd.payload().get("agentId"));
        int x = ((Number) cmd.payload().getOrDefault("x", 0)).intValue();
        int y = ((Number) cmd.payload().getOrDefault("y", 0)).intValue();
        boolean auto = Boolean.TRUE.equals(cmd.payload().getOrDefault("auto", false));

        x = clampX(x);
        y = clampY(y);

        s.agents.put(agentId, new ConcurrentHashMap<>(Map.of(
            "x", x, "y", y, "alive", true, "auto", auto
        )));

        payload.put("agentId", agentId);
        payload.put("x", x);
        payload.put("y", y);
        payload.put("auto", auto);

        EventEnvelope evt = appendAndPublishLocked(s, cmd.correlationId(), cmd.commandId(), "AgentCreated", payload);
        persistSimLocked(s);
        return evt;
      }

      if ("MoveAgent".equals(cmd.type())) {
        String agentId = String.valueOf(cmd.payload().get("agentId"));
        int x = ((Number) cmd.payload().getOrDefault("x", 0)).intValue();
        int y = ((Number) cmd.payload().getOrDefault("y", 0)).intValue();

        Map<String, Object> agent = s.agents.get(agentId);
        if (agent == null) throw new IllegalArgumentException("Agent not found: " + agentId);

        boolean alive = Boolean.TRUE.equals(agent.get("alive"));
        if (!alive) throw new IllegalStateException("Agent is dead: " + agentId);

        x = wrap(x, props.getWorldW());
        y = wrap(y, props.getWorldH());

        agent.put("x", x);
        agent.put("y", y);

        payload.put("agentId", agentId);
        payload.put("x", x);
        payload.put("y", y);
        payload.put("mode", "MANUAL");

        EventEnvelope evt = appendAndPublishLocked(s, cmd.correlationId(), cmd.commandId(), "AgentMoved", payload);
        persistSimLocked(s);
        return evt;
      }

      if ("KillAgent".equals(cmd.type())) {
        String agentId = String.valueOf(cmd.payload().get("agentId"));
        Map<String, Object> agent = s.agents.get(agentId);
        if (agent == null) throw new IllegalArgumentException("Agent not found: " + agentId);

        agent.put("alive", false);
        payload.put("agentId", agentId);

        EventEnvelope evt = appendAndPublishLocked(s, cmd.correlationId(), cmd.commandId(), "AgentDied", payload);
        persistSimLocked(s);
        return evt;
      }

      throw new IllegalArgumentException("Unknown command type: " + cmd.type());
    } finally {
      s.lock.unlock();
    }
  }

  // ---------- scheduler (ticks automáticos) ----------

  @Transactional
  @Scheduled(fixedDelay = 50)
  public void schedulerLoop() {
    long now = System.currentTimeMillis();

    for (SimState s : sims.values()) {
      if (s.status != SimulationStatus.RUNNING) continue;
      if (!s.lock.tryLock()) continue;

      try {
        int safety = 0;
        boolean changed = false;

        while (now >= s.nextTickAtMs && safety < 10) {
          advanceTicksLocked(s, 1, "RUN");
          s.nextTickAtMs += s.tickMs;
          safety++;
          changed = true;
        }

        if (changed) {
          persistSimLocked(s);
        }
      } finally {
        s.lock.unlock();
      }
    }
  }

  private void advanceTicksLocked(SimState s, int ticks, String source) {
    for (int i = 0; i < ticks; i++) {
      s.tick += 1;
      s.simTimeMs += s.tickMs;

      if (props.isEmitTickEvents()) {
        appendAndPublishLocked(
            s,
            UUID.randomUUID(),
            UUID.randomUUID(),
            "TickAdvanced",
            Map.of("tick", s.tick, "simTimeMs", s.simTimeMs, "source", source)
        );
      }

      if (props.isEnableAutoAgents()) {
        runAutoAgentsLocked(s);
      }
    }
  }

  private static final int[][] DIRS = new int[][]{
      { 0, 0},
      { 1, 0}, {-1, 0}, {0, 1}, {0,-1},
      { 1, 1}, { 1,-1}, {-1, 1}, {-1,-1},
  };

  private void runAutoAgentsLocked(SimState s) {
    List<String> ids = new ArrayList<>(s.agents.keySet());
    Collections.sort(ids);

    for (String agentId : ids) {
      Map<String, Object> agent = s.agents.get(agentId);
      if (agent == null) continue;

      boolean alive = Boolean.TRUE.equals(agent.get("alive"));
      boolean auto = Boolean.TRUE.equals(agent.getOrDefault("auto", false));
      if (!alive || !auto) continue;

      int x = ((Number) agent.getOrDefault("x", 0)).intValue();
      int y = ((Number) agent.getOrDefault("y", 0)).intValue();

      long h = hashMove(s.tick, agentId);

      // 20% chance de no moverse
      if (Math.floorMod(h >>> 10, 10) < 2) continue;

      int dirIdx = (int) Math.floorMod(h, DIRS.length);
      int[] d = DIRS[dirIdx];

      // paso 1 o 2
      int step = 1 + (int) Math.floorMod(h >>> 5, 2);

      int nx = clampX(x + d[0] * step);
      int ny = clampY(y + d[1] * step);

      nx = wrap(nx, props.getWorldW());
      ny = wrap(ny, props.getWorldH());

      if (nx == x && ny == y) continue;

      agent.put("x", nx);
      agent.put("y", ny);

      appendAndPublishLocked(
          s,
          UUID.randomUUID(),
          UUID.randomUUID(),
          "AgentMoved",
          Map.of("agentId", agentId, "x", nx, "y", ny, "mode", "AUTO", "tick", s.tick)
      );
    }
  }

  private long hashMove(long tick, String agentId) {
    long h = 1125899906842597L;
    h = 31 * h + tick;
    byte[] b = agentId.getBytes(StandardCharsets.UTF_8);
    for (byte value : b) h = 31 * h + value;
    return h;
  }

  private EventEnvelope appendAndPublishLocked(
      SimState s,
      UUID correlationId,
      UUID causationId,
      String eventType,
      Map<String, Object> payload
  ) {
    long nextSeq = s.lastSeq + 1;
    s.lastSeq = nextSeq;

    EventEnvelope evt = new EventEnvelope(
        UUID.randomUUID(),
        s.id,
        nextSeq,
        eventType,
        1,
        Instant.now(),
        s.simTimeMs,
        correlationId,
        causationId,
        payload
    );

    repo.insertEvent(
        s.id,
        evt.seq(),
        evt.eventId(),
        evt.type(),
        evt.schemaVersion(),
        evt.occurredAt(),
        evt.simTimeMs(),
        evt.correlationId(),
        evt.causationId(),
        evt.payload()
    );

    for (SseEmitter emitter : List.copyOf(s.emitters)) {
      try {
        emitter.send(SseEmitter.event().name("event").id(String.valueOf(evt.seq())).data(evt));
      } catch (Exception ex) {
        s.emitters.remove(emitter);
      }
    }

    return evt;
  }
}
