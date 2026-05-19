-- Set default ELO to 800 for new rows in public.users
-- Safe to run multiple times.

begin;

-- 1) Ensure column exists (if schema differs between environments)
alter table if exists public.users
  add column if not exists elo_rating int;

-- 2) New users will get 800 by default
alter table if exists public.users
  alter column elo_rating set default 800;

-- 3) Backfill only missing/invalid values
update public.users
set elo_rating = 800
where elo_rating is null
   or elo_rating <= 0;

-- Optional one-time migration (UNCOMMENT ONLY if needed):
-- update public.users
-- set elo_rating = 800
-- where elo_rating = 1000;

commit;

