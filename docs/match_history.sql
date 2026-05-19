-- Match history schema, RLS policies, and indexes
-- Storage setup (manual in Supabase UI):
-- 1) Create bucket: match-screens (public = false).
-- 2) RLS policy for storage.objects to allow authenticated upload to bucket.
-- Example:
-- create policy "match_screens_upload"
--   on storage.objects for insert
--   to authenticated
--   with check (bucket_id = 'match-screens' and auth.uid() = owner);


-- Enable required extension (if not enabled)
create extension if not exists pgcrypto;

-- Matches
create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  played_at timestamptz not null,
  map text not null,
  duration_seconds int not null,
  format text not null check (format in ('5v5','2v2')),
  ct_score int not null,
  t_score int not null,
  elo_delta int not null,
  mvp_profile_id uuid null references public.profiles(id) on delete set null,
  created_at timestamptz default now()
);

-- Ensure column exists when table already created
alter table public.matches
  add column if not exists created_by uuid references public.profiles(id) on delete cascade;
alter table public.matches
  alter column created_by set default auth.uid();

-- Teams
create table if not exists public.match_teams (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  side text not null check (side in ('ct','t')),
  team_score int not null
);

-- Participants
create table if not exists public.match_participants (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  team_id uuid not null references public.match_teams(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  is_mvp boolean default false,
  result text not null check (result in ('W','L')),
  kills int not null,
  deaths int not null,
  assists int not null,
  adr numeric(5,1) not null,
  rating numeric(3,2) not null
);

-- Match settings (map from ban-pick / lobby)
create table if not exists public.match_settings (
  match_id uuid primary key references public.matches(id) on delete cascade,
  map text not null,
  created_at timestamptz default now()
);

-- Match search requests (MVP matchmaking)
create table if not exists public.match_search_requests (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  mode text not null check (mode in ('5v5','2v2')),
  status text not null check (status in ('searching','created','cancelled')),
  created_at timestamptz default now()
);

-- Indexes
create index if not exists matches_played_at_idx on public.matches (played_at desc);
create index if not exists match_participants_profile_idx on public.match_participants (profile_id);
create index if not exists match_participants_match_idx on public.match_participants (match_id);
create index if not exists match_teams_match_idx on public.match_teams (match_id);
create unique index if not exists match_teams_unique_idx on public.match_teams (match_id, side);
create index if not exists match_search_requests_profile_idx on public.match_search_requests (profile_id);
create index if not exists match_search_requests_created_idx on public.match_search_requests (created_at desc);

-- RLS
alter table public.matches enable row level security;
alter table public.match_teams enable row level security;
alter table public.match_participants enable row level security;
alter table public.match_settings enable row level security;
alter table public.match_search_requests enable row level security;

-- Drop policies if they already exist (idempotent re-run)
drop policy if exists "matches_select_own" on public.matches;
drop policy if exists "matches_insert_own" on public.matches;
drop policy if exists "matches_update_own" on public.matches;
drop policy if exists "match_teams_select_own" on public.match_teams;
drop policy if exists "match_teams_insert_own" on public.match_teams;
drop policy if exists "match_teams_update_own" on public.match_teams;
drop policy if exists "match_teams_insert_all" on public.match_teams;
drop policy if exists "match_teams_all" on public.match_teams;
drop policy if exists "match_participants_select_own" on public.match_participants;
drop policy if exists "match_participants_insert_own" on public.match_participants;
drop policy if exists "match_participants_update_own" on public.match_participants;
drop policy if exists "match_settings_select_own" on public.match_settings;
drop policy if exists "match_settings_insert_own" on public.match_settings;
drop policy if exists "match_settings_update_own" on public.match_settings;
drop policy if exists "match_search_requests_select_own" on public.match_search_requests;
drop policy if exists "match_search_requests_insert_own" on public.match_search_requests;

-- Read only: users can read matches where they are participants
create policy "matches_select_own"
  on public.matches
  for select
  to authenticated
  using (
    created_by = auth.uid()
    or exists (
      select 1 from public.match_participants mp
      where mp.match_id = matches.id
        and mp.profile_id = auth.uid()
    )
  );

create policy "matches_insert_own"
  on public.matches
  for insert
  to authenticated
  with check (true);

create policy "matches_update_own"
  on public.matches
  for update
  to authenticated
  using (created_by = auth.uid())
  with check (created_by = auth.uid());

create policy "match_teams_select_own"
  on public.match_teams
  for select
  to authenticated
  using (
    exists (
      select 1 from public.match_participants mp
      where mp.match_id = match_teams.match_id
        and mp.profile_id = auth.uid()
    )
  );

create policy "match_teams_insert_own"
  on public.match_teams
  for insert
  to authenticated
  with check (true);

create policy "match_teams_insert_all"
  on public.match_teams
  for insert
  to authenticated
  with check (auth.role() = 'authenticated');

create policy "match_teams_all"
  on public.match_teams
  for all
  to authenticated
  using (true)
  with check (true);

create policy "match_teams_update_own"
  on public.match_teams
  for update
  to authenticated
  using (
    exists (
      select 1 from public.matches m
      where m.id = match_teams.match_id
        and m.created_by = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.matches m
      where m.id = match_teams.match_id
        and m.created_by = auth.uid()
    )
  );

create policy "match_participants_select_own"
  on public.match_participants
  for select
  to authenticated
  using (auth.role() = 'authenticated');

create policy "match_participants_insert_own"
  on public.match_participants
  for insert
  to authenticated
  with check (true);

create policy "match_participants_update_own"
  on public.match_participants
  for update
  to authenticated
  using (
    exists (
      select 1 from public.matches m
      where m.id = match_participants.match_id
        and m.created_by = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.matches m
      where m.id = match_participants.match_id
        and m.created_by = auth.uid()
    )
  );

create policy "match_settings_select_own"
  on public.match_settings
  for select
  to authenticated
  using (
    exists (
      select 1 from public.match_participants mp
      where mp.match_id = match_settings.match_id
        and mp.profile_id = auth.uid()
    )
  );

create policy "match_settings_insert_own"
  on public.match_settings
  for insert
  to authenticated
  with check (true);

create policy "match_settings_update_own"
  on public.match_settings
  for update
  to authenticated
  using (
    exists (
      select 1 from public.match_participants mp
      where mp.match_id = match_settings.match_id
        and mp.profile_id = auth.uid()
    )
  )
  with check (
    exists (
      select 1 from public.match_participants mp
      where mp.match_id = match_settings.match_id
        and mp.profile_id = auth.uid()
    )
  );

create policy "match_search_requests_select_own"
  on public.match_search_requests
  for select
  to authenticated
  using (auth.uid() = profile_id);

create policy "match_search_requests_insert_own"
  on public.match_search_requests
  for insert
  to authenticated
  with check (auth.uid() = profile_id);

-- Writes: restrict to service role / admin by default
revoke insert, update, delete on public.matches from authenticated, anon;
revoke insert, update, delete on public.match_teams from authenticated, anon;
revoke insert, update, delete on public.match_participants from authenticated, anon;
revoke insert, update, delete on public.match_settings from authenticated, anon;
revoke update, delete on public.match_search_requests from authenticated, anon;

-- Allow authenticated insert/update where policies exist
grant insert, update on public.matches to authenticated;
grant insert, update on public.match_teams to authenticated;
grant insert, update on public.match_participants to authenticated;
grant insert, update on public.match_settings to authenticated;
grant insert, update on public.match_search_requests to authenticated;
