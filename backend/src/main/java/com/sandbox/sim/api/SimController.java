package com.sandbox.sim.api;

import com.sandbox.sim.model.CommandEnvelope;
import com.sandbox.sim.model.EventEnvelope;
import com.sandbox.sim.model.Snapshot;
import com.sandbox.sim.runtime.InMemorySimRuntime;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

import java.util.List;
import java.util.Map;
import java.util.UUID;

@RestController
public class SimController {

  private final InMemorySimRuntime runtime;

  public SimController(InMemorySimRuntime runtime) {
    this.runtime = runtime;
  }

  @GetMapping("/simulations")
  public List<Map<String, Object>> list() {
    return runtime.listSims();
  }

  @PostMapping("/simulations")
  public Map<String, Object> createSim() {
    var s = runtime.createSim();
    return Map.of("id", s.id.toString(), "status", s.status);
  }

  @GetMapping("/simulations/{id}")
  public Map<String, Object> get(@PathVariable String id) {
    return runtime.getSimInfo(UUID.fromString(id));
  }

  @PostMapping("/simulations/{id}/start")
  public ResponseEntity<Void> start(@PathVariable String id) {
    runtime.start(UUID.fromString(id));
    return ResponseEntity.noContent().build();
  }

  @PostMapping("/simulations/{id}/pause")
  public ResponseEntity<Void> pause(@PathVariable String id) {
    runtime.pause(UUID.fromString(id));
    return ResponseEntity.noContent().build();
  }

  @PostMapping("/simulations/{id}/stop")
  public ResponseEntity<Void> stop(@PathVariable String id) {
    runtime.stop(UUID.fromString(id));
    return ResponseEntity.noContent().build();
  }

  @PostMapping("/simulations/{id}/reset")
  public ResponseEntity<Void> reset(@PathVariable String id) {
    runtime.reset(UUID.fromString(id));
    return ResponseEntity.noContent().build();
  }

  public record StepRequest(int ticks) {}

  @PostMapping("/simulations/{id}/step")
  public ResponseEntity<Void> step(@PathVariable String id, @RequestBody StepRequest req) {
    runtime.step(UUID.fromString(id), req.ticks());
    return ResponseEntity.noContent().build();
  }

  @GetMapping("/simulations/{id}/snapshot")
  public Snapshot snapshot(@PathVariable String id) {
    return runtime.snapshot(UUID.fromString(id));
  }

  @GetMapping("/simulations/{id}/events")
  public List<EventEnvelope> events(
      @PathVariable String id,
      @RequestParam(defaultValue = "0") long afterSeq,
      @RequestParam(defaultValue = "500") int limit
  ) {
    return runtime.eventsAfter(UUID.fromString(id), afterSeq, limit);
  }

  @PostMapping("/simulations/{id}/commands")
  public ResponseEntity<EventEnvelope> submitCommand(@PathVariable String id, @RequestBody CommandEnvelope cmd) {
    EventEnvelope evt = runtime.submitCommand(UUID.fromString(id), cmd);
    return ResponseEntity.ok(evt);
  }

  @GetMapping(value = "/simulations/{id}/stream", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
  public SseEmitter stream(@PathVariable String id) {
    return runtime.subscribe(UUID.fromString(id));
  }
}
