-- Exclusão de contas (LGPD, direito de eliminação). Idempotente.
-- account_deletions é só auditoria agregada: nenhum dado pessoal nem id de conta.
create table if not exists account_deletions (
  id uuid primary key default gen_random_uuid(),
  deleted_at timestamptz not null default now(),
  reason text not null check (reason in ('self', 'admin'))
);

revoke all on account_deletions from public;

-- Apagar o perfil apaga a conta (usuário, credenciais e sessões em cascata),
-- em vez de deixar um usuário órfão com dados de login.
alter table users drop constraint if exists users_profile_id_fkey;
alter table users
  add constraint users_profile_id_fkey
  foreign key (profile_id) references app_profiles(id) on delete cascade;

-- Eventos criados por um administrador excluído continuam existindo.
alter table app_events alter column created_by drop not null;
alter table app_events drop constraint if exists app_events_created_by_fkey;
alter table app_events
  add constraint app_events_created_by_fkey
  foreign key (created_by) references users(id) on delete set null;
