create table if not exists checkpoints (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references app_profiles(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 2 and 80),
  unit text check (char_length(unit) <= 20),
  target_value numeric(12, 2) not null check (target_value > 0),
  current_value numeric(12, 2) not null default 0 check (current_value >= 0),
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists checkpoints_profile_idx
  on checkpoints (profile_id, created_at desc);

revoke all on checkpoints from public;
