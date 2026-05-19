-- Fix for incorrect K/D/A persistence in match_import_result
-- Run in Supabase SQL Editor as-is.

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

  -- CT team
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

  -- T team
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
      winrate = stats.winrate,
      total_rating = stats.avg_rating
  from (
    select mp.profile_id,
           count(*) as total_matches,
           case when sum(mp.deaths) = 0 then sum(mp.kills)::numeric
                else (sum(mp.kills)::numeric / sum(mp.deaths)) end as kd_ratio,
           avg(mp.adr)::numeric(5,1) as avg_adr,
           (sum(case when mp.result = 'W' then 1 else 0 end)::numeric / count(*)) * 100 as winrate,
           avg(mp.rating)::numeric(6,2) as avg_rating
    from public.match_participants mp
    where mp.profile_id in (
      select distinct mp2.profile_id
      from public.match_participants mp2
      where mp2.match_id = v_history_id
    )
    group by mp.profile_id
  ) stats
  where p.id = stats.profile_id;

  return v_history_id;
end;
$$;

-- Optional: quick sanity check after function replacement
-- select proname, proargtypes::regtype[]
-- from pg_proc
-- where proname = 'match_import_result';
