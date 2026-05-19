-- HOTFIX: define missing function public.match_assign_teams(uuid)
-- Error fixed: function public.match_assign_teams(uuid) does not exist

begin;

create or replace function public.match_assign_teams(p_match_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_total int;
  v_team_size int;
begin
  -- queued rows for this match were marked as status='created' by matchmake_region
  select count(*)::int
    into v_total
  from public.match_queue q
  where q.match_id = p_match_id
    and q.status in ('created', 'matched');

  if v_total < 2 then
    return;
  end if;

  v_team_size := greatest(1, floor(v_total / 2.0)::int);

  -- idempotency for retries
  delete from public.match_players where match_id = p_match_id;

  insert into public.match_players (match_id, user_id, username, team)
  select
    p_match_id,
    q.user_id,
    coalesce(pr.username, 'Player'),
    case when row_number() over (order by random()) <= v_team_size then 'ct' else 't' end
  from public.match_queue q
  left join public.profiles pr on pr.id = q.user_id
  where q.match_id = p_match_id
    and q.status in ('created', 'matched');

  update public.match_players mp
  set is_captain = true
  where mp.id in (
    select x.id
    from (
      select id, team, row_number() over (partition by team order by created_at) as rn
      from public.match_players
      where match_id = p_match_id
    ) x
    where x.rn = 1
  );

  update public.match_queue
  set status = 'matched'
  where match_id = p_match_id
    and status = 'created';
end;
$$;

commit;

