alter table onboarding_profiles
  add column if not exists performance_answers jsonb;
