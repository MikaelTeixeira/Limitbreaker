-- Chat entre amigos (polling, sem websocket). Conversa direta é única por par
-- via direct_key canônica (ids em minúsculas, menor primeiro).
create table if not exists conversations (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('direct', 'group')),
  title text,
  direct_key text unique,
  created_by uuid references app_profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  last_message_at timestamptz not null default now(),
  check (
    (kind = 'group' and direct_key is null and char_length(btrim(title)) between 2 and 60)
    or (kind = 'direct' and title is null and direct_key is not null)
  )
);

create table if not exists conversation_members (
  conversation_id uuid not null references conversations(id) on delete cascade,
  profile_id uuid not null references app_profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('member', 'admin')),
  joined_at timestamptz not null default now(),
  last_read_at timestamptz,
  unique (conversation_id, profile_id)
);

create index if not exists conversation_members_profile_idx
  on conversation_members (profile_id);

create table if not exists messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references conversations(id) on delete cascade,
  sender_profile_id uuid not null references app_profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  deleted_at timestamptz
);

create index if not exists messages_conversation_created_idx
  on messages (conversation_id, created_at desc);

revoke all on conversations, conversation_members, messages from public;
