alter table health_assessments
  add column if not exists consent_accepted_at timestamptz;

update health_assessments
set consent_accepted_at = created_at
where consent_accepted_at is null;

alter table health_assessments
  alter column consent_accepted_at set not null,
  alter column consent_accepted_at set default now();

create table if not exists onboarding_profiles (
  profile_id uuid primary key references app_profiles(id) on delete cascade,
  primary_goal text not null check (
    primary_goal in (
      'gain_muscle', 'lose_fat', 'conditioning',
      'sports_performance', 'health', 'maintain_fitness'
    )
  ),
  completed_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists sport_priorities (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references app_profiles(id) on delete cascade,
  priority smallint not null check (priority between 1 and 3),
  sport text not null check (
    sport in ('strength', 'running', 'cycling', 'swimming', 'football', 'martial_arts')
  ),
  weight_percent smallint not null check (weight_percent in (75, 15, 10)),
  created_at timestamptz not null default now(),
  unique (profile_id, priority),
  unique (profile_id, sport),
  check (
    (priority = 1 and weight_percent = 75) or
    (priority = 2 and weight_percent = 15) or
    (priority = 3 and weight_percent = 10)
  )
);

create table if not exists physical_limitations (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references health_assessments(id) on delete cascade,
  region text not null check (char_length(trim(region)) between 2 and 50),
  limitation_type text not null check (char_length(trim(limitation_type)) between 2 and 50),
  intensity smallint not null check (intensity between 0 and 10),
  note text check (note is null or char_length(trim(note)) between 1 and 1000),
  created_at timestamptz not null default now()
);

create index if not exists physical_limitations_assessment_idx
  on physical_limitations (assessment_id);

revoke all on onboarding_profiles, sport_priorities, physical_limitations from public;
