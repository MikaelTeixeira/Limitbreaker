create table if not exists routines (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references app_profiles(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 60 and name = btrim(name)),
  category text not null default 'strength' check (category in ('strength', 'running', 'cycling', 'swimming')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

create table if not exists routine_exercises (
  id uuid primary key default gen_random_uuid(),
  routine_id uuid not null references routines(id) on delete cascade,
  position smallint not null check (position between 1 and 50),
  exercise_name text not null check (char_length(exercise_name) between 2 and 100),
  muscle_group text not null check (char_length(muscle_group) between 2 and 50),
  unique (routine_id, position)
);

create table if not exists routine_sets (
  id uuid primary key default gen_random_uuid(),
  routine_exercise_id uuid not null references routine_exercises(id) on delete cascade,
  set_number smallint not null check (set_number between 1 and 100),
  repetitions smallint not null check (repetitions between 1 and 1000),
  load_kg numeric(7, 2) not null check (load_kg >= 0 and load_kg <= 2000),
  unique (routine_exercise_id, set_number)
);

create unique index if not exists routines_profile_name_active_uidx
  on routines (profile_id, lower(name))
  where deleted_at is null;
create index if not exists routines_profile_active_idx
  on routines (profile_id, updated_at desc)
  where deleted_at is null;
create index if not exists routine_exercises_routine_idx
  on routine_exercises (routine_id, position);

revoke all on routines, routine_exercises, routine_sets from public;
