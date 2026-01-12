create table if not exists simulations (
  id uuid primary key,
  status text not null,
  tick bigint not null,
  tick_ms bigint not null,
  sim_time_ms bigint not null,
  last_seq bigint not null,
  updated_at timestamptz not null default now()
);

create table if not exists event_log (
  simulation_id uuid not null,
  seq bigint not null,
  event_id uuid not null,
  type text not null,
  schema_version int not null,
  occurred_at timestamptz not null,
  sim_time_ms bigint not null,
  correlation_id uuid,
  causation_id uuid,
  payload jsonb not null,
  primary key (simulation_id, seq),
  unique (event_id),
  foreign key (simulation_id) references simulations(id) on delete cascade
);

create table if not exists world_state (
  simulation_id uuid primary key,
  last_seq bigint not null,
  world jsonb not null,
  updated_at timestamptz not null default now(),
  foreign key (simulation_id) references simulations(id) on delete cascade
);

create index if not exists idx_event_log_sim_seq on event_log(simulation_id, seq);
