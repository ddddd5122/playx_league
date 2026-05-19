-- PlayX League: Friends + Party MVP
-- Цель: заявки в друзья, список друзей, инвайты в пати/лобби,
-- совместный запуск поиска лидером пати.

create extension if not exists pgcrypto;

-- ------------------------------------------------------------
-- 1) Core social tables
-- ------------------------------------------------------------

create table if not exists public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  receiver_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'rejected', 'cancelled')),
  created_at timestamptz not null default now(),
  responded_at timestamptz
);

create unique index if not exists friend_requests_unique_pending_pair_idx
  on public.friend_requests (least(sender_id, receiver_id), greatest(sender_id, receiver_id))
  where status = 'pending';

create index if not exists friend_requests_receiver_status_idx
  on public.friend_requests (receiver_id, status, created_at desc);

create index if not exists friend_requests_sender_status_idx
  on public.friend_requests (sender_id, status, created_at desc);


create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  user_a uuid not null references auth.users(id) on delete cascade,
  user_b uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint friendships_no_self check (user_a <> user_b)
);

create unique index if not exists friendships_unique_pair_idx
  on public.friendships (least(user_a, user_b), greatest(user_a, user_b));

create index if not exists friendships_user_a_idx on public.friendships(user_a, created_at desc);
create index if not exists friendships_user_b_idx on public.friendships(user_b, created_at desc);


create table if not exists public.parties (
  id uuid primary key default gen_random_uuid(),
  leader_id uuid not null references auth.users(id) on delete cascade,
  mode text not null default '2v2' check (mode in ('1v1','2v2','3v3','5v5')),
  region_id text not null default 'kz',
  status text not null default 'open' check (status in ('open','searching','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  search_started_at timestamptz
);

create index if not exists parties_leader_idx on public.parties(leader_id, status, updated_at desc);


create table if not exists public.party_members (
  id uuid primary key default gen_random_uuid(),
  party_id uuid not null references public.parties(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  is_ready boolean not null default true,
  joined_at timestamptz not null default now(),
  unique (party_id, user_id)
);

create unique index if not exists party_members_single_party_per_user_idx
  on public.party_members(user_id);

create index if not exists party_members_party_idx on public.party_members(party_id, joined_at asc);


create table if not exists public.party_invites (
  id uuid primary key default gen_random_uuid(),
  party_id uuid not null references public.parties(id) on delete cascade,
  inviter_id uuid not null references auth.users(id) on delete cascade,
  invitee_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','rejected','cancelled')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint party_invites_no_self check (inviter_id <> invitee_id)
);

create unique index if not exists party_invites_unique_pending_idx
  on public.party_invites (party_id, invitee_id)
  where status = 'pending';

create index if not exists party_invites_invitee_status_idx
  on public.party_invites(invitee_id, status, created_at desc);

create index if not exists party_invites_party_status_idx
  on public.party_invites(party_id, status, created_at desc);


alter table if exists public.match_queue
  add column if not exists party_id uuid references public.parties(id) on delete set null;

create index if not exists match_queue_party_idx
  on public.match_queue(party_id, status, created_at);

-- ------------------------------------------------------------
-- 2) Utility triggers
-- ------------------------------------------------------------

create or replace function public.touch_parties_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists parties_touch_updated_at on public.parties;
create trigger parties_touch_updated_at
before update on public.parties
for each row execute function public.touch_parties_updated_at();


create or replace function public.party_cleanup_if_empty(p_party_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_count int;
  v_leader uuid;
begin
  select count(*)::int into v_count
  from public.party_members
  where party_id = p_party_id;

  if v_count = 0 then
    update public.parties
    set status = 'closed'
    where id = p_party_id;
    return;
  end if;

  select p.leader_id into v_leader
  from public.parties p
  where p.id = p_party_id;

  if v_leader is null then
    return;
  end if;

  if not exists (
    select 1
    from public.party_members pm
    where pm.party_id = p_party_id
      and pm.user_id = v_leader
  ) then
    update public.parties p
    set leader_id = (
      select pm.user_id
      from public.party_members pm
      where pm.party_id = p_party_id
      order by pm.joined_at asc
      limit 1
    )
    where p.id = p_party_id;
  end if;
end;
$$;

-- ------------------------------------------------------------
-- 3) RLS
-- ------------------------------------------------------------

alter table public.friend_requests enable row level security;
alter table public.friendships enable row level security;
alter table public.parties enable row level security;
alter table public.party_members enable row level security;
alter table public.party_invites enable row level security;

drop policy if exists friend_requests_select_participants on public.friend_requests;
create policy friend_requests_select_participants
  on public.friend_requests
  for select
  to authenticated
  using (auth.uid() = sender_id or auth.uid() = receiver_id);

drop policy if exists friend_requests_insert_sender on public.friend_requests;
create policy friend_requests_insert_sender
  on public.friend_requests
  for insert
  to authenticated
  with check (auth.uid() = sender_id);

drop policy if exists friend_requests_update_participants on public.friend_requests;
create policy friend_requests_update_participants
  on public.friend_requests
  for update
  to authenticated
  using (auth.uid() = sender_id or auth.uid() = receiver_id)
  with check (auth.uid() = sender_id or auth.uid() = receiver_id);


drop policy if exists friendships_select_participants on public.friendships;
create policy friendships_select_participants
  on public.friendships
  for select
  to authenticated
  using (auth.uid() = user_a or auth.uid() = user_b);

drop policy if exists friendships_insert_participants on public.friendships;
create policy friendships_insert_participants
  on public.friendships
  for insert
  to authenticated
  with check (auth.uid() = user_a or auth.uid() = user_b);

drop policy if exists friendships_delete_participants on public.friendships;
create policy friendships_delete_participants
  on public.friendships
  for delete
  to authenticated
  using (auth.uid() = user_a or auth.uid() = user_b);


drop policy if exists parties_select_members on public.parties;
create policy parties_select_members
  on public.parties
  for select
  to authenticated
  using (
    exists (
      select 1 from public.party_members pm
      where pm.party_id = parties.id
        and pm.user_id = auth.uid()
    )
  );

drop policy if exists parties_insert_leader on public.parties;
create policy parties_insert_leader
  on public.parties
  for insert
  to authenticated
  with check (auth.uid() = leader_id);

drop policy if exists parties_update_leader on public.parties;
create policy parties_update_leader
  on public.parties
  for update
  to authenticated
  using (auth.uid() = leader_id)
  with check (auth.uid() = leader_id);


drop policy if exists party_members_select_members on public.party_members;
create policy party_members_select_members
  on public.party_members
  for select
  to authenticated
  using (
    exists (
      select 1 from public.party_members me
      where me.party_id = party_members.party_id
        and me.user_id = auth.uid()
    )
  );

drop policy if exists party_members_insert_self_or_leader on public.party_members;
create policy party_members_insert_self_or_leader
  on public.party_members
  for insert
  to authenticated
  with check (
    auth.uid() = user_id
    or exists (
      select 1 from public.parties p
      where p.id = party_members.party_id
        and p.leader_id = auth.uid()
    )
  );

drop policy if exists party_members_update_self_or_leader on public.party_members;
create policy party_members_update_self_or_leader
  on public.party_members
  for update
  to authenticated
  using (
    auth.uid() = user_id
    or exists (
      select 1 from public.parties p
      where p.id = party_members.party_id
        and p.leader_id = auth.uid()
    )
  )
  with check (
    auth.uid() = user_id
    or exists (
      select 1 from public.parties p
      where p.id = party_members.party_id
        and p.leader_id = auth.uid()
    )
  );

drop policy if exists party_members_delete_self_or_leader on public.party_members;
create policy party_members_delete_self_or_leader
  on public.party_members
  for delete
  to authenticated
  using (
    auth.uid() = user_id
    or exists (
      select 1 from public.parties p
      where p.id = party_members.party_id
        and p.leader_id = auth.uid()
    )
  );


drop policy if exists party_invites_select_participants on public.party_invites;
create policy party_invites_select_participants
  on public.party_invites
  for select
  to authenticated
  using (
    auth.uid() = inviter_id
    or auth.uid() = invitee_id
    or exists (
      select 1 from public.parties p
      where p.id = party_invites.party_id
        and p.leader_id = auth.uid()
    )
  );

drop policy if exists party_invites_insert_leader on public.party_invites;
create policy party_invites_insert_leader
  on public.party_invites
  for insert
  to authenticated
  with check (
    auth.uid() = inviter_id
    and exists (
      select 1 from public.parties p
      where p.id = party_invites.party_id
        and p.leader_id = auth.uid()
    )
  );

drop policy if exists party_invites_update_participants on public.party_invites;
create policy party_invites_update_participants
  on public.party_invites
  for update
  to authenticated
  using (
    auth.uid() = inviter_id
    or auth.uid() = invitee_id
    or exists (
      select 1 from public.parties p
      where p.id = party_invites.party_id
        and p.leader_id = auth.uid()
    )
  )
  with check (
    auth.uid() = inviter_id
    or auth.uid() = invitee_id
    or exists (
      select 1 from public.parties p
      where p.id = party_invites.party_id
        and p.leader_id = auth.uid()
    )
  );

-- ------------------------------------------------------------
-- 4) RPC: friends
-- ------------------------------------------------------------

drop function if exists public.send_friend_request(text);
create or replace function public.send_friend_request(p_player_id text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender uuid := auth.uid();
  v_receiver uuid;
  v_existing_pending uuid;
  v_existing_friendship uuid;
  v_req_id uuid;
begin
  if v_sender is null then
    raise exception 'auth required';
  end if;

  select id into v_receiver
  from public.profiles
  where lower(coalesce(st_id, '')) = lower(trim(p_player_id))
  limit 1;

  if v_receiver is null then
    raise exception 'player id not found';
  end if;

  if v_receiver = v_sender then
    raise exception 'cannot add self';
  end if;

  select f.id into v_existing_friendship
  from public.friendships f
  where (f.user_a = v_sender and f.user_b = v_receiver)
     or (f.user_a = v_receiver and f.user_b = v_sender)
  limit 1;

  if v_existing_friendship is not null then
    raise exception 'already friends';
  end if;

  select fr.id into v_existing_pending
  from public.friend_requests fr
  where fr.status = 'pending'
    and least(fr.sender_id, fr.receiver_id) = least(v_sender, v_receiver)
    and greatest(fr.sender_id, fr.receiver_id) = greatest(v_sender, v_receiver)
  limit 1;

  if v_existing_pending is not null then
    return v_existing_pending;
  end if;

  insert into public.friend_requests(sender_id, receiver_id, status)
  values (v_sender, v_receiver, 'pending')
  returning id into v_req_id;

  return v_req_id;
end;
$$;


drop function if exists public.respond_friend_request(uuid, text);
create or replace function public.respond_friend_request(p_request_id uuid, p_action text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_req public.friend_requests%rowtype;
  v_status text := lower(trim(p_action));
begin
  if v_user is null then
    raise exception 'auth required';
  end if;

  select * into v_req
  from public.friend_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'request not found';
  end if;

  if v_req.receiver_id <> v_user then
    raise exception 'only receiver can respond';
  end if;

  if v_req.status <> 'pending' then
    return;
  end if;

  if v_status not in ('accepted', 'rejected') then
    raise exception 'invalid action';
  end if;

  update public.friend_requests
  set status = v_status,
      responded_at = now()
  where id = p_request_id;

  if v_status = 'accepted' then
    insert into public.friendships(user_a, user_b)
    values (least(v_req.sender_id, v_req.receiver_id), greatest(v_req.sender_id, v_req.receiver_id))
    on conflict do nothing;
  end if;
end;
$$;


drop function if exists public.list_incoming_friend_requests();
create or replace function public.list_incoming_friend_requests()
returns table(
  request_id uuid,
  sender_id uuid,
  sender_username text,
  sender_elo int,
  sender_avatar text,
  created_at timestamptz
)
language sql
security definer
set search_path = public
as $$
  select
    fr.id as request_id,
    fr.sender_id,
    coalesce(p.username, 'Игрок') as sender_username,
    coalesce(p.total_rating::int, 999) as sender_elo,
    upper(left(coalesce(p.username, '?'), 1)) as sender_avatar,
    fr.created_at
  from public.friend_requests fr
  left join public.profiles p on p.id = fr.sender_id
  where fr.receiver_id = auth.uid()
    and fr.status = 'pending'
  order by fr.created_at desc;
$$;


drop function if exists public.list_my_friends();
create or replace function public.list_my_friends()
returns table(
  friend_id uuid,
  username text,
  elo int,
  avatar text
)
language sql
security definer
set search_path = public
as $$
  with me as (
    select auth.uid() as uid
  ), friend_ids as (
    select case when f.user_a = me.uid then f.user_b else f.user_a end as friend_id
    from public.friendships f, me
    where f.user_a = me.uid or f.user_b = me.uid
  )
  select
    fi.friend_id,
    coalesce(p.username, 'Игрок') as username,
    coalesce(p.total_rating::int, 999) as elo,
    upper(left(coalesce(p.username, '?'), 1)) as avatar
  from friend_ids fi
  left join public.profiles p on p.id = fi.friend_id
  order by coalesce(p.username, 'Игрок') asc;
$$;

-- ------------------------------------------------------------
-- 5) RPC: party / invites
-- ------------------------------------------------------------

drop function if exists public.party_get_or_create(text, text);
create or replace function public.party_get_or_create(p_mode text default '2v2', p_region_id text default 'kz')
returns uuid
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
  join public.parties p on p.id = pm.party_id
  where pm.user_id = v_user
    and p.status in ('open','searching')
  order by p.updated_at desc
  limit 1;

  if v_party_id is not null then
    return v_party_id;
  end if;

  insert into public.parties(leader_id, mode, region_id, status)
  values (v_user, coalesce(nullif(trim(p_mode), ''), '2v2'), coalesce(nullif(trim(p_region_id), ''), 'kz'), 'open')
  returning id into v_party_id;

  insert into public.party_members(party_id, user_id, is_ready)
  values (v_party_id, v_user, true)
  on conflict do nothing;

  return v_party_id;
end;
$$;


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
begin
  if v_user is null then
    raise exception 'auth required';
  end if;

  select party_id into v_party_id
  from public.party_members
  where user_id = v_user
  limit 1;

  if v_party_id is null then
    return;
  end if;

  delete from public.party_members
  where party_id = v_party_id
    and user_id = v_user;

  perform public.party_cleanup_if_empty(v_party_id);
end;
$$;


drop function if exists public.party_set_ready(boolean);
create or replace function public.party_set_ready(p_ready boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.party_members
  set is_ready = coalesce(p_ready, false)
  where user_id = auth.uid();
end;
$$;


drop function if exists public.party_update_settings(text, text);
create or replace function public.party_update_settings(p_mode text, p_region_id text)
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

  if not exists (
    select 1 from public.parties p
    where p.id = v_party_id
      and p.leader_id = v_user
  ) then
    return;
  end if;

  update public.parties
  set mode = coalesce(nullif(trim(p_mode), ''), mode),
      region_id = coalesce(nullif(trim(p_region_id), ''), region_id)
  where id = v_party_id;
end;
$$;


drop function if exists public.get_my_party_state();
create or replace function public.get_my_party_state()
returns table(
  party_id uuid,
  leader_id uuid,
  party_mode text,
  party_region text,
  party_status text,
  member_user_id uuid,
  member_username text,
  member_elo int,
  member_avatar text,
  member_ready boolean
)
language sql
security definer
set search_path = public
as $$
  with my_party as (
    select pm.party_id
    from public.party_members pm
    where pm.user_id = auth.uid()
    limit 1
  )
  select
    p.id as party_id,
    p.leader_id,
    p.mode as party_mode,
    p.region_id as party_region,
    p.status as party_status,
    pm.user_id as member_user_id,
    coalesce(pr.username, 'Игрок') as member_username,
    coalesce(pr.total_rating::int, 999) as member_elo,
    upper(left(coalesce(pr.username, '?'), 1)) as member_avatar,
    pm.is_ready as member_ready
  from my_party mp
  join public.parties p on p.id = mp.party_id
  join public.party_members pm on pm.party_id = p.id
  left join public.profiles pr on pr.id = pm.user_id
  order by pm.joined_at asc;
$$;


drop function if exists public.list_incoming_party_invites();
create or replace function public.list_incoming_party_invites()
returns table(
  invite_id uuid,
  party_id uuid,
  inviter_id uuid,
  inviter_username text,
  inviter_avatar text,
  party_mode text,
  party_region text,
  created_at timestamptz
)
language sql
security definer
set search_path = public
as $$
  select
    pi.id as invite_id,
    pi.party_id,
    pi.inviter_id,
    coalesce(pr.username, 'Игрок') as inviter_username,
    upper(left(coalesce(pr.username, '?'), 1)) as inviter_avatar,
    p.mode as party_mode,
    p.region_id as party_region,
    pi.created_at
  from public.party_invites pi
  join public.parties p on p.id = pi.party_id
  left join public.profiles pr on pr.id = pi.inviter_id
  where pi.invitee_id = auth.uid()
    and pi.status = 'pending'
  order by pi.created_at desc;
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

  if not exists (
    select 1 from public.parties p
    where p.id = v_party_id
      and p.leader_id = v_user
  ) then
    raise exception 'only leader can cancel search';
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

-- ------------------------------------------------------------
-- 6) Grants for authenticated users to call RPC
-- ------------------------------------------------------------

grant execute on function public.send_friend_request(text) to authenticated;
grant execute on function public.respond_friend_request(uuid, text) to authenticated;
grant execute on function public.list_incoming_friend_requests() to authenticated;
grant execute on function public.list_my_friends() to authenticated;

grant execute on function public.party_get_or_create(text, text) to authenticated;
grant execute on function public.party_invite_friend(uuid) to authenticated;
grant execute on function public.party_respond_invite(uuid, text) to authenticated;
grant execute on function public.party_leave() to authenticated;
grant execute on function public.party_set_ready(boolean) to authenticated;
grant execute on function public.party_update_settings(text, text) to authenticated;
grant execute on function public.get_my_party_state() to authenticated;
grant execute on function public.list_incoming_party_invites() to authenticated;
grant execute on function public.party_start_search(text, text) to authenticated;
grant execute on function public.party_cancel_search() to authenticated;

