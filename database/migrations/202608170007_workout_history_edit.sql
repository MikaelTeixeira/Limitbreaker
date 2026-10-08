alter table workout_sessions
  add column if not exists deleted_at timestamptz;
alter table workout_sessions
  add column if not exists updated_at timestamptz not null default now();

create index if not exists workout_sessions_profile_active_idx
  on workout_sessions (profile_id, performed_at desc)
  where deleted_at is null;
