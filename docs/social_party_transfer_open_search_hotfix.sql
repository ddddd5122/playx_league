-- Hotfix: party transfer on invite accept + open-size party search
-- Run in Supabase SQL editor AFTER base social migration.

drop function if exists public.party_invite_friend(uuid);
create or replace function public.party_invite_friend(p_friend_user_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_party_id uuid;
  v_party_mode text;
  v_max_members int;
  v_member_count int;
  v_invite_id uuid;
begin
  if v_user is null then
    raise exception 'auth required';
  end if;
  if p_friend_user_id is null or p_friend_user_id = v_user then
    raise exception 'invalid invitee';
  end if;

  if not exists (
    select 1
    from public.friendships f
    where (f.user_a = v_user and f.user_b = p_friend_user_id)
       or (f.user_a = p_friend_user_id and f.user_b = v_user)
  ) then
    raise exception 'invitee is not your friend';
  end if;

  select public.party_get_or_create('2v2', 'kz') into v_party_id;

  select p.mode into v_party_mode
  from public.parties p
  where p.id = v_party_id;

  if not exists (
    select 1 from public.parties p where p.id = v_party_id and p.leader_id = v_user
  ) then
    raise exception 'only leader can invite';
  end if;

  v_max_members := case v_party_mode
    when '1v1' then 1
    when '2v2' then 2
    when '3v3' then 3
    when '5v5' then 5
    else 2
  end;

  select count(*)::int into v_member_count
  from public.party_members pm
  where pm.party_id = v_party_id;

  if v_member_count >= v_max_members then
    raise exception 'party is full';
  end if;

  insert into public.party_invites(party_id, inviter_id, invitee_id, status)
  values (v_party_id, v_user, p_friend_user_id, 'pending')
  on conflict (party_id, invitee_id) where (status = 'pending') do update
    set created_at = now()
  returning id into v_invite_id;

  return v_invite_id;
end;
$$;


drop function if exists public.party_respond_invite(uuid, text);
create or replace function public.party_respond_invite(p_invite_id uuid, p_action text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_inv public.party_invites%rowtype;
  v_party public.parties%rowtype;
  v_old_party_id uuid;
  v_action text := lower(trim(p_action));
begin
  if v_user is null then
    raise exception 'auth required';
  end if;

  select * into v_inv
  from public.party_invites
  where id = p_invite_id
  for update;

  if not found then
    raise exception 'invite not found';
  end if;

  if v_inv.invitee_id <> v_user then
    raise exception 'only invitee can respond';
  end if;

  if v_inv.status <> 'pending' then
    return v_inv.party_id;
  end if;

  if v_action not in ('accepted','rejected') then
    raise exception 'invalid action';
  end if;

  update public.party_invites
  set status = v_action,
      responded_at = now()
  where id = p_invite_id;

  if v_action = 'accepted' then
    select pm.party_id into v_old_party_id
    from public.party_members pm
    where pm.user_id = v_user
    limit 1;

    select * into v_party
    from public.parties
    where id = v_inv.party_id
      and status = 'open'
    for update;

    if not found then
      raise exception 'party closed';
    end if;

    if v_old_party_id is not null and v_old_party_id <> v_inv.party_id then
      delete from public.party_members
      where party_id = v_old_party_id
        and user_id = v_user;

      perform public.party_cleanup_if_empty(v_old_party_id);
    end if;

    insert into public.party_members(party_id, user_id, is_ready)
    values (v_inv.party_id, v_user, true)
    on conflict do nothing;
  end if;

  return v_inv.party_id;
end;
$$;


drop function if exists public.party_start_search(text, text);
create or replace function public.party_start_search(p_region_id text, p_mode text)
returns setof uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_party_id uuid;
  v_leader uuid;
  v_mode text := coalesce(nullif(trim(p_mode), ''), '2v2');
  v_region text := coalesce(nullif(trim(p_region_id), ''), 'kz');
  v_member_count int;
  v_uid uuid;
  v_queue_id uuid;
begin
  if v_user is null then
    raise exception 'auth required';
  end if;

  select pm.party_id into v_party_id
  from public.party_members pm
  where pm.user_id = v_user
  limit 1;

  if v_party_id is null then
    raise exception 'party not found';
  end if;

  select p.leader_id into v_leader
  from public.parties p
  where p.id = v_party_id
  for update;

  if v_leader <> v_user then
    raise exception 'only leader can start search';
  end if;

  select count(*)::int into v_member_count
  from public.party_members pm
  where pm.party_id = v_party_id;

  if v_member_count <= 0 then
    raise exception 'party has no members';
  end if;

  update public.parties
  set mode = v_mode,
      region_id = v_region,
      status = 'searching',
      search_started_at = now()
  where id = v_party_id;

  update public.match_queue
  set status = 'cancelled'
  where user_id in (
    select pm.user_id from public.party_members pm where pm.party_id = v_party_id
  )
    and status = 'queued';

  for v_uid in
    select pm.user_id
    from public.party_members pm
    where pm.party_id = v_party_id
    order by pm.joined_at asc
  loop
    insert into public.match_queue(user_id, region_id, mode, status, party_id)
    values (v_uid, v_region, v_mode, 'queued', v_party_id)
    returning id into v_queue_id;

    return next v_queue_id;
  end loop;

  return;
end;
$$;

