-- Minimal matchmaking schema for PlayX League (test purposes)

create extension if not exists pgcrypto;

-- Queue of players waiting for a match
create table if not exists public.match_queue (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  region_id text not null,
  mode text not null default '2v2' check (mode in ('1v1','2v2','5v5')),
  status text not null default 'queued',
  match_id uuid null references public.matchmaking_matches(id) on delete set null,
  created_at timestamptz not null default now()
);

-- Match core (use matchmaking_matches as canonical for matchmaking flow)
alter table if exists public.matchmaking_matches
  add column if not exists region_id text,
  add column if not exists status text default 'forming',
  add column if not exists map_id text,
  add column if not exists lobby_link text,
  add column if not exists result_ct_score int,
  add column if not exists result_t_score int,
  add column if not exists result_json text,
  add column if not exists result_imported_at timestamptz,
  add column if not exists result_imported_by uuid references auth.users(id) on delete set null,
  add column if not exists history_match_id uuid references public.matches(id) on delete set null,
  add column if not exists phase_started_at timestamptz default now(),
  add column if not exists updated_at timestamptz default now();

-- Players inside a match
create table if not exists public.match_players (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matchmaking_matches(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  username text,
  team text not null check (team in ('ct','t')),
  is_captain boolean not null default false,
  accepted boolean,
  created_at timestamptz not null default now()
);

-- Match events (veto bans, etc.)
create table if not exists public.match_events (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matchmaking_matches(id) on delete cascade,
  type text not null,
  team text,
  map_id text,
  auto boolean default false,
  created_at timestamptz not null default now()
);

create index if not exists match_queue_region_idx on public.match_queue(region_id, status, mode);
create index if not exists match_players_match_idx on public.match_players(match_id);
create index if not exists match_events_match_idx on public.match_events(match_id, type);

-- Keep updated_at fresh on matchmaking_matches
create or replace function public.touch_matchmaking_matches_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists matchmaking_matches_touch_updated_at on public.matchmaking_matches;
create trigger matchmaking_matches_touch_updated_at
before update on public.matchmaking_matches
for each row
execute function public.touch_matchmaking_matches_updated_at();

-- RLS (minimal for testing)
alter table public.match_queue enable row level security;
alter table public.matchmaking_matches enable row level security;
alter table public.match_players enable row level security;
alter table public.match_events enable row level security;

-- Queue policies
DROP POLICY IF EXISTS "queue_select_own" ON public.match_queue;
DROP POLICY IF EXISTS "queue_insert_own" ON public.match_queue;
DROP POLICY IF EXISTS "queue_update_own" ON public.match_queue;

CREATE POLICY "queue_select_own" ON public.match_queue
  FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "queue_insert_own" ON public.match_queue
  FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "queue_update_own" ON public.match_queue
  FOR UPDATE USING (auth.uid() = user_id);

-- Matchmaking matches policies
DROP POLICY IF EXISTS "matchmaking_matches_select_all" ON public.matchmaking_matches;
DROP POLICY IF EXISTS "matchmaking_matches_update_all" ON public.matchmaking_matches;
DROP POLICY IF EXISTS "matchmaking_matches_insert_all" ON public.matchmaking_matches;

CREATE POLICY "matchmaking_matches_select_all" ON public.matchmaking_matches
  FOR SELECT USING (auth.role() = 'authenticated');
-- NOTE: Do not allow broad updates; use captain-only policy below for result updates
CREATE POLICY "matchmaking_matches_insert_all" ON public.matchmaking_matches
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

-- RPC: import match result from captain (creates history + participants and updates stats)
drop function if exists public.match_import_result(uuid, int, int, jsonb);
create or replace function public.match_import_result(
  p_match_id uuid,
  p_ct_score int,
  p_t_score int,
  p_payload jsonb
)
returns uuid
language plpgsql
as $$
declare
  v_history_id uuid;
  v_ct_team_id uuid;
  v_t_team_id uuid;
  v_ct_won boolean;
  v_rounds int;
  v_safe_rounds int;
  v_player jsonb;
  v_side text;
  v_username text;
  v_profile_id uuid;
  v_k int;
  v_a int;
  v_d int;
  v_rating numeric;
  v_adr numeric;
begin
  -- Ensure captain
  if not exists (
    select 1 from public.match_players mp
    where mp.match_id = p_match_id
      and mp.user_id = auth.uid()
      and mp.is_captain = true
  ) then
    raise exception 'Only captain can import result';
  end if;

  -- Create history match
  insert into public.matches (created_by, played_at, map, duration_seconds, format, ct_score, t_score, elo_delta)
  values (auth.uid(), now(), coalesce((select m.map_id from public.matchmaking_matches m where m.id = p_match_id), 'Unknown'), 0, '2v2', p_ct_score, p_t_score, 0)
  returning id into v_history_id;

  insert into public.match_teams (match_id, side, team_score)
  values (v_history_id, 'ct', p_ct_score)
  returning id into v_ct_team_id;

  insert into public.match_teams (match_id, side, team_score)
  values (v_history_id, 't', p_t_score)
  returning id into v_t_team_id;

  v_ct_won := p_ct_score > p_t_score;
  v_rounds := p_ct_score + p_t_score;
  v_safe_rounds := case when v_rounds = 0 then 1 else v_rounds end;

  -- Insert participants from payload
  for v_player in select * from jsonb_array_elements(coalesce(p_payload->'ct_team', '[]'::jsonb)) loop
    v_side := 'ct';
    v_username := regexp_replace(lower(trim(coalesce(v_player->>'nick', ''))), '[^a-z0-9]+', '', 'g');
    if v_username = '' then continue; end if;
    select id into v_profile_id
    from public.profiles
    where regexp_replace(lower(username), '[^a-z0-9]+', '', 'g') = v_username
    limit 1;
    if v_profile_id is null then continue; end if;
    v_k := coalesce((v_player->>'k')::int, 0);
    v_a := coalesce((v_player->>'a')::int, 0);
    v_d := coalesce((v_player->>'d')::int, 0);
    v_adr := round((v_k * 100.0) / v_safe_rounds, 1);
    v_rating := round((((v_k::numeric / v_safe_rounds) * 1.2 + (v_a::numeric / v_safe_rounds) * 0.5 + (1 - (v_d::numeric / v_safe_rounds))) / 2), 2);
    insert into public.match_participants (match_id, team_id, profile_id, is_mvp, result, kills, deaths, assists, adr, rating)
    values (v_history_id, v_ct_team_id, v_profile_id, false, case when v_ct_won then 'W' else 'L' end, v_k, v_d, v_a, v_adr, v_rating);
  end loop;

  for v_player in select * from jsonb_array_elements(coalesce(p_payload->'t_team', '[]'::jsonb)) loop
    v_side := 't';
    v_username := regexp_replace(lower(trim(coalesce(v_player->>'nick', ''))), '[^a-z0-9]+', '', 'g');
    if v_username = '' then continue; end if;
    select id into v_profile_id
    from public.profiles
    where regexp_replace(lower(username), '[^a-z0-9]+', '', 'g') = v_username
    limit 1;
    if v_profile_id is null then continue; end if;
    v_k := coalesce((v_player->>'k')::int, 0);
    v_a := coalesce((v_player->>'a')::int, 0);
    v_d := coalesce((v_player->>'d')::int, 0);
    v_adr := round((v_k * 100.0) / v_safe_rounds, 1);
    v_rating := round((((v_k::numeric / v_safe_rounds) * 1.2 + (v_a::numeric / v_safe_rounds) * 0.5 + (1 - (v_d::numeric / v_safe_rounds))) / 2), 2);
    insert into public.match_participants (match_id, team_id, profile_id, is_mvp, result, kills, deaths, assists, adr, rating)
    values (v_history_id, v_t_team_id, v_profile_id, false, case when v_ct_won then 'L' else 'W' end, v_k, v_d, v_a, v_adr, v_rating);
  end loop;

  -- Update matchmaking match with result
  update public.matchmaking_matches
  set result_ct_score = p_ct_score,
      result_t_score = p_t_score,
      result_json = p_payload::text,
      result_imported_at = now(),
      result_imported_by = auth.uid(),
      history_match_id = v_history_id
  where id = p_match_id;

  -- Recalculate profile stats for affected users
  update public.profiles p
  set total_matches_played = stats.total_matches,
      kd_ratio = stats.kd_ratio,
      adr = stats.avg_adr,
      winrate = stats.winrate,
      total_rating = stats.avg_rating
  from (
    select mp.profile_id,
           count(*) as total_matches,
           case when sum(mp.deaths) = 0 then sum(mp.kills)::numeric
                else (sum(mp.kills)::numeric / sum(mp.deaths)) end as kd_ratio,
           avg(mp.adr)::numeric(5,1) as avg_adr,
           (sum(case when mp.result = 'W' then 1 else 0 end)::numeric / count(*)) * 100 as winrate,
           avg(mp.rating)::numeric(6,2) as avg_rating
    from public.match_participants mp
    where mp.profile_id in (select distinct mp2.profile_id from public.match_participants mp2 where mp2.match_id = v_history_id)
    group by mp.profile_id
  ) stats
  where p.id = stats.profile_id;

  return v_history_id;
end;
$$;

-- Match players policies
DROP POLICY IF EXISTS "players_select_all" ON public.match_players;
DROP POLICY IF EXISTS "players_update_own" ON public.match_players;
DROP POLICY IF EXISTS "players_insert_all" ON public.match_players;

CREATE POLICY "players_select_all" ON public.match_players
  FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "players_update_own" ON public.match_players
  FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "players_insert_all" ON public.match_players
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

-- Match events policies
DROP POLICY IF EXISTS "events_select_all" ON public.match_events;
DROP POLICY IF EXISTS "events_insert_all" ON public.match_events;

CREATE POLICY "events_select_all" ON public.match_events
  FOR SELECT USING (auth.role() = 'authenticated');
CREATE POLICY "events_insert_all" ON public.match_events
  FOR INSERT WITH CHECK (auth.role() = 'authenticated');

-- Allow players to read result fields via matchmaking_matches
DROP POLICY IF EXISTS "matchmaking_matches_select_players" ON public.matchmaking_matches;
CREATE POLICY "matchmaking_matches_select_players" ON public.matchmaking_matches
  FOR SELECT
  USING (
    auth.role() = 'authenticated'
    and exists (
      select 1 from public.match_players mp
      where mp.match_id = matchmaking_matches.id
        and mp.user_id = auth.uid()
    )
  );

-- Matchmaking match result update (captain only)
DROP POLICY IF EXISTS "matchmaking_matches_update_captain" ON public.matchmaking_matches;
CREATE POLICY "matchmaking_matches_update_captain" ON public.matchmaking_matches
  FOR UPDATE
  USING (
    exists (
      select 1 from public.match_players mp
      where mp.match_id = matchmaking_matches.id
        and mp.user_id = auth.uid()
        and mp.is_captain = true
    )
  )
  WITH CHECK (
    exists (
      select 1 from public.match_players mp
      where mp.match_id = matchmaking_matches.id
        and mp.user_id = auth.uid()
        and mp.is_captain = true
    )
  );

-- RPC: collect queued players in region+mode, create match, random teams
drop function if exists public.matchmake_region(text, text);
create or replace function public.matchmake_region(p_region_id text, p_mode text default '2v2')
returns void
language plpgsql
security definer
as $$
declare
  queued_ids uuid[];
  v_match_id uuid;
  v_team_size int;
begin
  v_team_size := case
    when matchmake_region.p_mode = '1v1' then 1
    when matchmake_region.p_mode = '2v2' then 2
    when matchmake_region.p_mode = '5v5' then 5
    else 2
  end;
  select array_agg(id) into queued_ids
  from (
    select id
    from public.match_queue
    where status = 'queued'
      and match_id is null
      and match_queue.region_id = matchmake_region.p_region_id
      and match_queue.mode = matchmake_region.p_mode
    order by created_at
    limit v_team_size * 2
  ) mq;

  if queued_ids is null or array_length(queued_ids, 1) < (v_team_size * 2) then
    return;
  end if;

  insert into public.matchmaking_matches (region_id, status, created_at, phase_started_at)
  values (matchmake_region.p_region_id, 'accept', now(), now())
  returning id into v_match_id;

  insert into public.match_players (match_id, user_id, username, team)
  select v_match_id,
         mq.user_id,
         coalesce(p.username, 'Player'),
         case when row_number() over (order by random()) <= v_team_size then 'ct' else 't' end
  from public.match_queue mq
  left join public.profiles p on p.id = mq.user_id
  where mq.id = any(queued_ids);

  update public.match_players set is_captain = true
  where id in (
    select id from (
      select id, team, row_number() over (partition by team order by created_at) as rn
      from public.match_players
      where match_id = v_match_id
    ) t where rn = 1
  );

  update public.match_queue
  set status = 'matched', match_id = v_match_id
  where id = any(queued_ids);
end;
$$;

-- Atomic status transition helper
create or replace function public.match_set_status(
  p_match_id uuid,
  p_new_status text,
  p_expected_status text default null
)
returns boolean
language plpgsql
security definer
as $$
declare
  v_updated int;
begin
  update public.matchmaking_matches
  set status = p_new_status,
      phase_started_at = now()
  where id = p_match_id
    and (p_expected_status is null or status = p_expected_status);
  get diagnostics v_updated = row_count;
  return v_updated > 0;
end;
$$;

-- Set map + lobby atomically once veto completed
create or replace function public.match_try_set_map_and_lobby(
  p_match_id uuid,
  p_map_id text
)
returns boolean
language plpgsql
security definer
as $$
declare
  v_updated int;
begin
  update public.matchmaking_matches
  set map_id = p_map_id,
      status = 'lobby',
      phase_started_at = now()
  where id = p_match_id
    and status = 'veto'
    and (map_id is null or map_id = p_map_id);
  get diagnostics v_updated = row_count;
  return v_updated > 0;
end;
$$;

-- Update lobby link and ensure lobby status
create or replace function public.match_set_lobby_link(
  p_match_id uuid,
  p_link text
)
returns boolean
language plpgsql
security definer
as $$
declare
  v_updated int;
begin
  update public.matchmaking_matches
  set lobby_link = p_link,
      status = case when status = 'lobby' then status else 'lobby' end,
      phase_started_at = case when status = 'lobby' then phase_started_at else now() end
  where id = p_match_id;
  get diagnostics v_updated = row_count;
  return v_updated > 0;
end;
$$;

-- Finalize veto on server when last map remains
create or replace function public.match_finalize_veto(p_match_id uuid)
returns void
language plpgsql
security definer
as $$
declare
  maps text[] := array['breeze','dune','hanami','province','rust','sandstone','zone7'];
  remaining text[];
begin
  select array_agg(m) into remaining
  from unnest(maps) as m
  where not exists (
    select 1 from public.match_events e
    where e.match_id = p_match_id
      and e.type = 'ban'
      and e.map_id = m
  );

  if remaining is not null and array_length(remaining, 1) = 1 then
    perform public.match_try_set_map_and_lobby(p_match_id, remaining[1]);
  end if;
end;
$$;

-- Ensure FK points to matchmaking_matches (canonical table for matchmaking)
alter table public.match_queue
  drop constraint if exists match_queue_match_id_fkey;
alter table public.match_queue
  add constraint match_queue_match_id_fkey
  foreign key (match_id)
  references public.matchmaking_matches(id)
  on delete set null;

-- Cleanup helpers (optional, run manually if you have legacy data)
-- 1) Remove queue rows with broken match_id
-- update public.match_queue mq
-- set match_id = null, status = 'queued'
-- where match_id is not null
--   and not exists (select 1 from public.matchmaking_matches mm where mm.id = mq.match_id);
-- 2) Remove old matches from public.matches created by previous matchmaking
-- delete from public.matches m
-- where m.status in ('accept','veto','lobby','cancelled')
--   and not exists (select 1 from public.matchmaking_matches mm where mm.id = m.id);

-- Trigger: run matchmaking as soon as a player is queued
create or replace function public.match_queue_after_insert()
returns trigger
language plpgsql
security definer
as $$
begin
  perform public.matchmake_region(new.region_id, new.mode);
  return new;
end;
$$;

drop trigger if exists match_queue_after_insert on public.match_queue;
create trigger match_queue_after_insert
after insert on public.match_queue
for each row
execute function public.match_queue_after_insert();

-- Trigger: auto-finalize veto after each ban
create or replace function public.match_events_after_insert()
returns trigger
language plpgsql
security definer
as $$
begin
  if new.type = 'ban' then
    perform public.match_finalize_veto(new.match_id);
  end if;
  return new;
end;
$$;

drop trigger if exists match_events_after_insert on public.match_events;
create trigger match_events_after_insert
after insert on public.match_events
for each row
execute function public.match_events_after_insert();

-- Watchdog: auto-resolve stuck matches and auto-ban on veto timeout
create or replace function public.match_watchdog()
returns void
language plpgsql
security definer
as $$
declare
  v_match record;
  v_maps text[] := array['breeze','dune','hanami','province','rust','sandstone','zone7'];
  v_remaining text[];
  v_random_map text;
begin
  -- Accept timeout: cancel matches stuck in accept > 90s
  update public.matchmaking_matches
  set status = 'cancelled', phase_started_at = now()
  where status = 'accept' and now() - phase_started_at > interval '90 seconds';

  -- Veto watchdog: if veto stuck > 60s, auto-ban one remaining map
  for v_match in
    select id from public.matchmaking_matches
    where status = 'veto' and now() - phase_started_at > interval '60 seconds'
  loop
    select array_agg(m) into v_remaining
    from unnest(v_maps) as m
    where not exists (
      select 1 from public.match_events e
      where e.match_id = v_match.id
        and e.type = 'ban'
        and e.map_id = m
    );

    if v_remaining is not null and array_length(v_remaining, 1) > 1 then
      v_random_map := v_remaining[1 + (floor(random() * array_length(v_remaining, 1))::int)];
      insert into public.match_events (match_id, type, team, map_id, auto)
      values (v_match.id, 'ban', 'ct', v_random_map, true);
    elsif v_remaining is not null and array_length(v_remaining, 1) = 1 then
      perform public.match_try_set_map_and_lobby(v_match.id, v_remaining[1]);
    end if;
  end loop;

  -- Lobby timeout: if lobby stuck > 10 minutes, cancel
  update public.matchmaking_matches
  set status = 'cancelled', phase_started_at = now()
  where status = 'lobby' and now() - phase_started_at > interval '10 minutes';
end;
$$;

-- Optional pg_cron schedule (Supabase): run watchdog every 10 seconds
-- select cron.schedule('match_watchdog_10s', '*/10 * * * * *', $$select public.match_watchdog();$$);
