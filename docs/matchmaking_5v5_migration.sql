-- 5v5 rollout for matchmaking (safe to run multiple times)

-- 1) Allow 5v5 in queue mode
alter table if exists public.match_queue
  add column if not exists mode text not null default '2v2';

alter table if exists public.match_queue
  drop constraint if exists match_queue_mode_check;

alter table if exists public.match_queue
  add constraint match_queue_mode_check check (mode in ('1v1','2v2','5v5'));

-- 2) Keep index compatible with mode filtering
drop index if exists public.match_queue_region_idx;
create index if not exists match_queue_region_idx
  on public.match_queue(region_id, status, mode);

-- 3) Update matcher RPC to support 5v5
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
