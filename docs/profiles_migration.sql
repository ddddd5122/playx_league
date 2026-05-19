-- Optional: add indexes for lookups (non-unique username)
create index if not exists profiles_username_idx on public.profiles (username);
create index if not exists profiles_st_id_idx on public.profiles (st_id);

-- Ensure defaults if table was created without them
alter table public.profiles
  alter column created_at set default now(),
  alter column last_seen set default now(),
  alter column status set default 'offline';

-- Allow fractional rating values
alter table public.profiles
  alter column total_rating type numeric(5,2)
  using total_rating::numeric;
