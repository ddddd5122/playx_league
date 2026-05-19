-- 1) Check queue rows in live test window
select id, user_id, region_id, mode, status, match_id, created_at
from public.match_queue
where created_at > now() - interval '30 minutes'
order by created_at desc
limit 100;

-- 2) Check created matchmaking matches
select id, region_id, status, created_at, phase_started_at, map_id, lobby_link
from public.matchmaking_matches
where created_at > now() - interval '30 minutes'
order by created_at desc
limit 100;

-- 3) Check team assignment for latest match
select mp.match_id, mp.user_id, mp.username, mp.team, mp.is_captain, mp.accepted, mp.created_at
from public.match_players mp
where mp.match_id = (
  select id from public.matchmaking_matches order by created_at desc limit 1
)
order by mp.created_at asc;

-- 4) Verify mode check actually includes 1v1/2v2/3v3/5v5
select conname, pg_get_constraintdef(c.oid) as definition
from pg_constraint c
join pg_class t on t.oid = c.conrelid
join pg_namespace n on n.oid = t.relnamespace
where n.nspname = 'public'
  and t.relname = 'match_queue'
  and c.conname = 'match_queue_mode_check';

-- 5) Verify current matcher function body contains 1v1/2v2/3v3/5v5 mapping
select pg_get_functiondef(p.oid)
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname = 'matchmake_region'
limit 1;

-- 6) Sanity trigger check: queue insert trigger exists
select tgname, tgenabled
from pg_trigger tg
join pg_class t on t.oid = tg.tgrelid
join pg_namespace n on n.oid = t.relnamespace
where n.nspname = 'public'
  and t.relname = 'match_queue'
  and not tg.tgisinternal;
