-- Hotfix: real friends presence status (online/offline/ingame)
-- Replaces list_my_friends() to return presence fields.

drop function if exists public.list_my_friends();
create or replace function public.list_my_friends()
returns table(
  friend_id uuid,
  username text,
  elo int,
  avatar text,
  presence_status text,
  presence_text text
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
  ), friend_base as (
    select
      fi.friend_id,
      coalesce(p.username, 'Игрок') as username,
      coalesce(p.total_rating::int, 999) as elo,
      upper(left(coalesce(p.username, '?'), 1)) as avatar,
      p.last_seen,
      exists (
        select 1
        from public.match_players mp
        join public.matchmaking_matches mm on mm.id = mp.match_id
        where mp.user_id = fi.friend_id
          and mm.status in ('accept', 'veto', 'lobby')
      ) as is_in_match
    from friend_ids fi
    left join public.profiles p on p.id = fi.friend_id
  )
  select
    fb.friend_id,
    fb.username,
    fb.elo,
    fb.avatar,
    case
      when fb.is_in_match then 'ingame'
      when coalesce(fb.last_seen, to_timestamp(0)) >= now() - interval '2 minutes' then 'online'
      else 'offline'
    end as presence_status,
    case
      when fb.is_in_match then 'В матче'
      when coalesce(fb.last_seen, to_timestamp(0)) >= now() - interval '2 minutes' then 'Онлайн'
      else 'Офлайн'
    end as presence_text
  from friend_base fb
  order by
    case
      when fb.is_in_match then 0
      when coalesce(fb.last_seen, to_timestamp(0)) >= now() - interval '2 minutes' then 1
      else 2
    end,
    fb.username asc;
$$;

grant execute on function public.list_my_friends() to authenticated;
