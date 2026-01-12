package com.sandbox.sim.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "sim")
public class SimProperties {

  private int worldW = 20;
  private int worldH = 20;

  public int getWorldW() { return worldW; }
  public void setWorldW(int worldW) { this.worldW = worldW; }

  public int getWorldH() { return worldH; }
  public void setWorldH(int worldH) { this.worldH = worldH; }

  private long tickMs = 250;
  private boolean emitTickEvents = false;
  private boolean enableAutoAgents = true;

  public long getTickMs() { return tickMs; }
  public void setTickMs(long tickMs) { this.tickMs = tickMs; }

  public boolean isEmitTickEvents() { return emitTickEvents; }
  public void setEmitTickEvents(boolean emitTickEvents) { this.emitTickEvents = emitTickEvents; }

  public boolean isEnableAutoAgents() { return enableAutoAgents; }
  public void setEnableAutoAgents(boolean enableAutoAgents) { this.enableAutoAgents = enableAutoAgents; }
}