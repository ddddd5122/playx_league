-- 1) Найти ваш profile_id по auth user_id (если нужно)
-- замените UUID ниже на значение users.user_id из вашей таблицы public.users
select id, username
from public.profiles
where id = 'd7697bbf-c8ec-4005-908c-52f3c6913d61';

-- 2) Последние 20 матчей именно для вашего profile_id
-- показывает реальную дату матча, чтобы сверить с UI
select
  mp.profile_id,
  mp.match_id,
  m.played_at,
  m.created_at,
  m.map,
  mp.result,
  mp.kills,
  mp.deaths,
  mp.assists
from public.match_participants mp
join public.matches m on m.id = mp.match_id
where mp.profile_id = 'd7697bbf-c8ec-4005-908c-52f3c6913d61'
order by m.played_at desc, m.created_at desc
limit 20;

-- 3) Проверка, есть ли более свежие матчи, но без вашей строки в participants
-- (т.е. матч создан, но в вашу историю не попадает)
select
  m.id,
  m.played_at,
  m.created_at,
  m.map
from public.matches m
where m.played_at > now() - interval '30 days'
  and not exists (
    select 1
    from public.match_participants mp
    where mp.match_id = m.id
      and mp.profile_id = 'd7697bbf-c8ec-4005-908c-52f3c6913d61'
  )
order by m.played_at desc
limit 20;

-- 4) Что происходит в matchmaking_matches (сырые матчмейкинг-матчи)
-- если здесь есть свежие записи, а в matches нет, значит финализация/импорт результата не срабатывает
select
  mm.id,
  mm.created_at,
  mm.phase_started_at,
  mm.updated_at,
  mm.status,
  mm.map_id,
  mm.history_match_id,
  mm.result_imported_at
from public.matchmaking_matches mm
order by coalesce(mm.phase_started_at, mm.updated_at, mm.created_at) desc
limit 30;

-- 5) Проверка «зависших» matchmaking-матчей за 30 дней
-- статус не завершён и при этом history_match_id/result_imported_at пустые
select
  mm.id,
  mm.created_at,
  mm.phase_started_at,
  mm.updated_at,
  mm.status,
  mm.map_id,
  mm.history_match_id,
  mm.result_imported_at
from public.matchmaking_matches mm
where coalesce(mm.phase_started_at, mm.updated_at, mm.created_at) > now() - interval '30 days'
  and mm.status not in ('completed', 'cancelled')
  and mm.history_match_id is null
order by coalesce(mm.phase_started_at, mm.updated_at, mm.created_at) desc;

-- 6) Точный чек: есть ли ваш profile_id в participants для конкретного history_match_id
-- текущие значения уже подставлены из вашей сессии
select
  mp.match_id,
  mp.profile_id,
  p.username,
  mp.result,
  mp.kills,
  mp.deaths,
  mp.assists,
  mp.rating
from public.match_participants mp
left join public.profiles p on p.id = mp.profile_id
where mp.match_id = '56fbb9c1-e2cd-41e2-86bd-b01b003faaf6'
order by mp.rating desc;

-- 7) Булева проверка именно вашего profile_id
select exists (
  select 1
  from public.match_participants mp
  where mp.match_id = '56fbb9c1-e2cd-41e2-86bd-b01b003faaf6'
    and mp.profile_id = 'd7697bbf-c8ec-4005-908c-52f3c6913d61'
) as my_profile_present;
