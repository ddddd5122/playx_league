-- HOTFIX: restore matchmaking for all modes (1v1 / 2v2 / 3v3 / 5v5)
-- Run as one script in Supabase SQL editor.

begin;

-- 1) Mode constraints
alter table if exists public.match_queue
  drop constraint if exists match_queue_mode_check;

alter table if exists public.match_queue
  add constraint match_queue_mode_check
  check (mode in ('1v1','2v2','3v3','5v5'));

-- 2) Replace old one-arg matcher with mode-aware matcher
drop function if exists public.matchmake_region(text);
drop function if exists public.matchmake_region(text, text);

create or replace function public.matchmake_region(p_region_id text, p_mode text default '2v2')
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_team_size int;
  v_rows public.match_queue[];
  v_match_id uuid;
  v_i int;
begin
  v_team_size := case
    when p_mode = '1v1' then 1
    when p_mode = '2v2' then 2
    when p_mode = '3v3' then 3
    when p_mode = '5v5' then 5
    else 2
  end;

  select array_agg(q order by q.created_at)
    into v_rows
  from (
    select *
    from public.match_queue
    where status = 'queued'
      and match_id is null
      and region_id = p_region_id
      and mode = p_mode
    order by created_at
    limit v_team_size * 2
  ) q;

  if v_rows is null or array_length(v_rows, 1) < v_team_size * 2 then
    return;
  end if;

  insert into public.matchmaking_matches (region_id, status, created_at, phase_started_at)
  values (p_region_id, 'accept', now(), now())
  returning id into v_match_id;

  for v_i in 1..array_length(v_rows, 1) loop
    update public.match_queue
       set match_id = v_match_id,
           status = 'created'
     where id = v_rows[v_i].id;
  end loop;

  perform public.match_assign_teams(v_match_id);
end;
$$;

-- 3) Ensure queue trigger calls mode-aware matcher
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

commit;

-- Optional cleanup (run manually if needed):
-- update public.match_queue set status='cancelled' where status='queued' and created_at < now() - interval '2 hours';
