-- Hotfix: allow any party member to cancel search,
-- and cancel party search when a member leaves during searching.

drop function if exists public.party_cancel_search();
create or replace function public.party_cancel_search()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_party_id uuid;
begin
  if v_user is null then
    raise exception 'auth required';
  end if;

  select pm.party_id into v_party_id
  from public.party_members pm
  where pm.user_id = v_user
  limit 1;

  if v_party_id is null then
    return;
  end if;

  update public.match_queue
  set status = 'cancelled'
  where party_id = v_party_id
    and status = 'queued';

  update public.parties
  set status = 'open',
      search_started_at = null
  where id = v_party_id;
end;
$$;


drop function if exists public.party_leave();
create or replace function public.party_leave()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_party_id uuid;
  v_party_status text;
begin
  if v_user is null then
    raise exception 'auth required';
  end if;

  select pm.party_id into v_party_id
  from public.party_members pm
  where pm.user_id = v_user
  limit 1;

  if v_party_id is null then
    return;
  end if;

  select p.status into v_party_status
  from public.parties p
  where p.id = v_party_id
  for update;

  if coalesce(v_party_status, 'open') = 'searching' then
    update public.match_queue
    set status = 'cancelled'
    where party_id = v_party_id
      and status = 'queued';

    update public.parties
    set status = 'open',
        search_started_at = null
    where id = v_party_id;
  end if;

  delete from public.party_members
  where party_id = v_party_id
    and user_id = v_user;

  perform public.party_cleanup_if_empty(v_party_id);
end;
$$;

grant execute on function public.party_cancel_search() to authenticated;
grant execute on function public.party_leave() to authenticated;
