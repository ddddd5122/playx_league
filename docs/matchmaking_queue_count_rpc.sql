-- RPC for real queue count across users (not limited by RLS select-own)
-- Run in Supabase SQL Editor.

begin;

create or replace function public.get_queue_count(p_region_id text, p_mode text)
returns integer
language sql
security definer
set search_path = public
as $$
  select count(*)::int
  from public.match_queue q
  where q.status = 'queued'
    and q.match_id is null
    and q.region_id = p_region_id
    and q.mode = p_mode;
$$;

revoke all on function public.get_queue_count(text, text) from public;
grant execute on function public.get_queue_count(text, text) to authenticated;
grant execute on function public.get_queue_count(text, text) to anon;

commit;
