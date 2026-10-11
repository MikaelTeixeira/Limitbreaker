-- Identidade Google vinculada ao perfil; dados físicos são preenchidos no onboarding.
alter table app_profiles add column if not exists google_sub text;
create unique index if not exists app_profiles_google_sub_key
  on app_profiles (google_sub) where google_sub is not null;
alter table app_profiles alter column age drop not null;
alter table app_profiles alter column height_cm drop not null;
alter table app_profiles alter column weight_kg drop not null;
alter table users alter column password_hash drop not null;
revoke all on app_profiles from public;
revoke all on users from public;
