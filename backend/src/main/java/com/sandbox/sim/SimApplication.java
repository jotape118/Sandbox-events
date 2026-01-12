package com.sandbox.sim;

import com.sandbox.sim.config.SimProperties;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.scheduling.annotation.EnableScheduling;

@EnableScheduling
@EnableConfigurationProperties(SimProperties.class)
@SpringBootApplication
public class SimApplication {
  public static void main(String[] args) {
    SpringApplication.run(SimApplication.class, args);
  }
}
