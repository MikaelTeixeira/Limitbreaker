-- Alfabeto sem ambíguos (sem 0, O, 1, I, L). A API gera o código com
-- Random.secure no cadastro. Esta função (gen_random_uuid, CSPRNG do servidor)
-- cobre o backfill e inserções diretas, como a semente do administrador.
create or replace function new_friend_code()
returns text
language sql
volatile
as 'select ''LB-'' || string_agg(substr(''ABCDEFGHJKMNPQRSTUVWXYZ23456789'', 1 + (get_byte(b.bytes, i.n) % 31), 1), '''' order by i.n) from (select decode(replace(gen_random_uuid()::text, ''-'', ''''), ''hex'') as bytes) b, generate_series(0, 7) as i(n)';

alter table app_profiles
  add column if not exists friend_code text;

update app_profiles set friend_code = new_friend_code() where friend_code is null;

alter table app_profiles alter column friend_code set default new_friend_code();
alter table app_profiles alter column friend_code set not null;

alter table app_profiles drop constraint if exists app_profiles_friend_code_format;
alter table app_profiles
  add constraint app_profiles_friend_code_format
  check (friend_code ~ '^LB-[A-HJKMNP-Z2-9]{8}$');

create unique index if not exists app_profiles_friend_code_uidx
  on app_profiles (friend_code);

create table if not exists friend_requests (
  id uuid primary key default gen_random_uuid(),
  from_profile_id uuid not null references app_profiles(id) on delete cascade,
  to_profile_id uuid not null references app_profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  check (from_profile_id <> to_profile_id)
);

-- No máximo um convite pendente por par, em qualquer direção.
create unique index if not exists friend_requests_pending_pair_uidx
  on friend_requests (least(from_profile_id, to_profile_id), greatest(from_profile_id, to_profile_id))
  where status = 'pending';
create index if not exists friend_requests_to_pending_idx
  on friend_requests (to_profile_id) where status = 'pending';
create index if not exists friend_requests_from_pending_idx
  on friend_requests (from_profile_id) where status = 'pending';

-- Par ordenado (profile_a < profile_b): uma linha por amizade.
create table if not exists friendships (
  profile_a uuid not null references app_profiles(id) on delete cascade,
  profile_b uuid not null references app_profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (profile_a, profile_b),
  check (profile_a < profile_b)
);

create index if not exists friendships_profile_b_idx on friendships (profile_b);

revoke all on friend_requests, friendships from public;
