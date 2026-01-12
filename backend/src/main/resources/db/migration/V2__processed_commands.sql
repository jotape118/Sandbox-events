create table if not exists processed_commands (
  simulation_id uuid not null,
  command_id uuid not null,
  processed_at timestamptz not null default now(),
  primary key (simulation_id, command_id),
  foreign key (simulation_id) references simulations(id) on delete cascade
);

create index if not exists idx_processed_commands_sim on processed_commands(simulation_id);
