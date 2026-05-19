-- Elo V1 rollout (team expected score + personal weighted modifier)
-- Run in Supabase SQL editor after matchmaking_mvp.sql and match_import_result_fix.sql.

begin;

alter table if exists public.matchmaking_matches
  add column if not exists elo_applied_at timestamptz,
  add column if not exists elo_version text;

create table if not exists public.rating_changes (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matchmaking_matches(id) on delete cascade,
  history_match_id uuid references public.matches(id) on delete set null,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  old_rating int not null,
  new_rating int not null,
  delta int not null,
  k_factor int not null,
  expected_score numeric(8,6) not null,
  actual_score numeric(4,2) not null,
  performance_multiplier numeric(8,6) not null,
  elo_version text not null,
  created_at timestamptz not null default now(),
  unique (match_id, profile_id)
);

create index if not exists rating_changes_match_idx on public.rating_changes(match_id);
create index if not exists rating_changes_profile_idx on public.rating_changes(profile_id, created_at desc);

alter table public.rating_changes enable row level security;

drop policy if exists "rating_changes_select_own" on public.rating_changes;
create policy "rating_changes_select_own"
  on public.rating_changes
  for select
  using (
    exists (
      select 1
      from public.match_players mp
      where mp.match_id = rating_changes.match_id
        and mp.user_id = auth.uid()
    )
  );

revoke all on public.rating_changes from anon;
grant select on public.rating_changes to authenticated;

create or replace function public.apply_match_elo(p_match_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_history_match_id uuid;
  v_ct_score int;
  v_t_score int;
  v_rounds int;
  v_elo_version text := 'v1_team_expected_personal_weighted';
begin
  -- Lock row and enforce idempotency.
  select mm.history_match_id, mm.result_ct_score, mm.result_t_score
    into v_history_match_id, v_ct_score, v_t_score
  from public.matchmaking_matches mm
  where mm.id = p_match_id
  for update;

  if not found then
    raise exception 'match not found: %', p_match_id;
  end if;

  if exists (
    select 1 from public.matchmaking_matches mm
    where mm.id = p_match_id and mm.elo_applied_at is not null
  ) then
    return false;
  end if;

  if v_history_match_id is null then
    raise exception 'history_match_id is null for match %', p_match_id;
  end if;

  if v_ct_score is null or v_t_score is null then
    raise exception 'match score is null for match %', p_match_id;
  end if;

  v_rounds := greatest(1, v_ct_score + v_t_score);

  with participants as (
    select
      mp.profile_id,
      mt.side,
      mp.kills,
      mp.deaths,
      mp.assists,
      mp.adr,
      mp.is_mvp,
      mp.result,
      greatest(0, coalesce(p.total_rating, 800)::int) as old_rating,
      greatest(0, coalesce(p.total_matches_played, 0)) as total_matches_played
    from public.match_participants mp
    join public.match_teams mt on mt.id = mp.team_id
    join public.profiles p on p.id = mp.profile_id
    where mp.match_id = v_history_match_id
      and mt.side in ('ct', 't')
  ),
  team_avg as (
    select side, avg(old_rating::numeric) as avg_rating
    from participants
    group by side
  ),
  expected as (
    select
      1.0 / (1.0 + power(10.0, ((coalesce(t.avg_rating, 800) - coalesce(ct.avg_rating, 800)) / 400.0))) as e_ct
    from team_avg ct
    full outer join team_avg t on t.side = 't'
    where ct.side = 'ct' or ct.side is null
    limit 1
  ),
  base as (
    select
      p.profile_id,
      p.side,
      p.old_rating,
      case
        when p.total_matches_played < 16 then 40
        when p.total_matches_played <= 80 then 28
        when p.total_matches_played <= 300 then 20
        else 14
      end as k_factor,
      case
        when p.side = 'ct' then coalesce(e.e_ct, 0.5)
        else 1.0 - coalesce(e.e_ct, 0.5)
      end as expected_score,
      case
        when p.result = 'W' then 1.0
        when p.result = 'D' then 0.5
        else 0.0
      end as actual_score,
      (
        0.45 * (coalesce(p.kills, 0)::numeric / v_rounds::numeric) +
        0.20 * (coalesce(p.assists, 0)::numeric / v_rounds::numeric) -
        0.20 * (coalesce(p.deaths, 0)::numeric / v_rounds::numeric) +
        0.15 * least(1.8, greatest(0.0, coalesce(p.adr, 0)::numeric / 100.0)) +
        (case when coalesce(p.is_mvp, false) then 0.05 else 0.0 end)
      ) as perf_raw
    from participants p
    cross join expected e
  ),
  weighted as (
    select
      b.*,
      avg(b.perf_raw) over (partition by b.side) as team_perf_avg,
      (b.k_factor::numeric * (b.actual_score - b.expected_score)) as base_delta
    from base b
  ),
  normalized as (
    select
      w.*,
      least(1.15, greatest(0.85, w.perf_raw / greatest(0.01, w.team_perf_avg))) as multiplier,
      (w.base_delta * least(1.15, greatest(0.85, w.perf_raw / greatest(0.01, w.team_perf_avg)))) as delta_raw
    from weighted w
  ),
  rounded as (
    select
      n.*,
      round(n.delta_raw)::int as delta_rounded,
      (n.delta_raw - round(n.delta_raw)::int) as residual
    from normalized n
  ),
  team_sums as (
    select
      side,
      round(sum(base_delta))::int as target_sum,
      sum(delta_rounded)::int as rounded_sum,
      (round(sum(base_delta))::int - sum(delta_rounded)::int) as diff
    from rounded
    group by side
  ),
  ranked as (
    select
      r.*,
      ts.diff,
      row_number() over (partition by r.side order by r.residual desc, r.profile_id) as rn_pos,
      row_number() over (partition by r.side order by r.residual asc, r.profile_id) as rn_neg
    from rounded r
    join team_sums ts on ts.side = r.side
  ),
  final_delta as (
    select
      profile_id,
      old_rating,
      k_factor,
      expected_score,
      actual_score,
      multiplier,
      delta_rounded +
      case
        when diff > 0 and rn_pos <= diff then 1
        when diff < 0 and rn_neg <= abs(diff) then -1
        else 0
      end as delta
    from ranked
  ),
  updated as (
    update public.profiles p
    set total_rating = greatest(0, coalesce(p.total_rating, 800)::int + fd.delta)
    from final_delta fd
    where p.id = fd.profile_id
    returning p.id as profile_id,
              fd.old_rating,
              greatest(0, coalesce(p.total_rating, 800)::int) as new_rating,
              fd.delta,
              fd.k_factor,
              fd.expected_score,
              fd.actual_score,
              fd.multiplier
  )
  insert into public.rating_changes (
    match_id,
    history_match_id,
    profile_id,
    old_rating,
    new_rating,
    delta,
    k_factor,
    expected_score,
    actual_score,
    performance_multiplier,
    elo_version
  )
  select
    p_match_id,
    v_history_match_id,
    u.profile_id,
    u.old_rating,
    u.new_rating,
    u.delta,
    u.k_factor,
    round(u.expected_score::numeric, 6),
    round(u.actual_score::numeric, 2),
    round(u.multiplier::numeric, 6),
    v_elo_version
  from updated u;

  update public.matchmaking_matches
  set elo_applied_at = now(),
      elo_version = v_elo_version
  where id = p_match_id;

  return true;
end;
$$;

revoke all on function public.apply_match_elo(uuid) from public;
grant execute on function public.apply_match_elo(uuid) to authenticated;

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
  v_username text;
  v_profile_id uuid;
  v_k int;
  v_a int;
  v_d int;
  v_rating numeric;
  v_adr numeric;
begin
  if not exists (
    select 1 from public.match_players mp
    where mp.match_id = p_match_id
      and mp.user_id = auth.uid()
      and mp.is_captain = true
  ) then
    raise exception 'Only captain can import result';
  end if;

  if exists (
    select 1
    from public.matchmaking_matches mm
    where mm.id = p_match_id
      and mm.history_match_id is not null
  ) then
    raise exception 'Result already imported for match %', p_match_id;
  end if;

  insert into public.matches (created_by, played_at, map, duration_seconds, format, ct_score, t_score, elo_delta)
  values (
    auth.uid(),
    now(),
    coalesce((select m.map_id from public.matchmaking_matches m where m.id = p_match_id), 'Unknown'),
    0,
    '2v2',
    p_ct_score,
    p_t_score,
    0
  )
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

  for v_player in
    select * from jsonb_array_elements(coalesce(p_payload->'ct_team', '[]'::jsonb))
  loop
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
    values (
      v_history_id,
      v_ct_team_id,
      v_profile_id,
      false,
      case when v_ct_won then 'W' else 'L' end,
      v_k,
      v_d,
      v_a,
      v_adr,
      v_rating
    );
  end loop;

  for v_player in
    select * from jsonb_array_elements(coalesce(p_payload->'t_team', '[]'::jsonb))
  loop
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
    values (
      v_history_id,
      v_t_team_id,
      v_profile_id,
      false,
      case when v_ct_won then 'L' else 'W' end,
      v_k,
      v_d,
      v_a,
      v_adr,
      v_rating
    );
  end loop;

  update public.matchmaking_matches
  set result_ct_score = p_ct_score,
      result_t_score = p_t_score,
      result_json = p_payload::text,
      result_imported_at = now(),
      result_imported_by = auth.uid(),
      history_match_id = v_history_id
  where id = p_match_id;

  update public.profiles p
  set total_matches_played = stats.total_matches,
      kd_ratio = stats.kd_ratio,
      adr = stats.avg_adr,
      winrate = stats.winrate
  from (
    select mp.profile_id,
           count(*) as total_matches,
           case when sum(mp.deaths) = 0 then sum(mp.kills)::numeric
                else (sum(mp.kills)::numeric / sum(mp.deaths)) end as kd_ratio,
           avg(mp.adr)::numeric(5,1) as avg_adr,
           (sum(case when mp.result = 'W' then 1 else 0 end)::numeric / count(*)) * 100 as winrate
    from public.match_participants mp
    where mp.profile_id in (
      select distinct mp2.profile_id
      from public.match_participants mp2
      where mp2.match_id = v_history_id
    )
    group by mp.profile_id
  ) stats
  where p.id = stats.profile_id;

  perform public.apply_match_elo(p_match_id);

  return v_history_id;
end;
$$;

commit;
