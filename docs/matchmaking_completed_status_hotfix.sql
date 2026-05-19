-- Auto-complete matchmaking match when final score is written.
-- Safe to run multiple times.

create or replace function public.matchmaking_auto_complete_on_result()
returns trigger
language plpgsql
as $$
begin
  if new.result_ct_score is not null and new.result_t_score is not null then
    new.status := 'completed';
  end if;
  return new;
end;
$$;

drop trigger if exists matchmaking_matches_auto_complete_on_result on public.matchmaking_matches;

create trigger matchmaking_matches_auto_complete_on_result
before update on public.matchmaking_matches
for each row
execute function public.matchmaking_auto_complete_on_result();

