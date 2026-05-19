-- Enable RLS on profiles table
alter table public.profiles enable row level security;

-- Allow anyone to read public profiles (username is публичный)
drop policy if exists "profiles_select_public" on public.profiles;
create policy "profiles_select_public"
  on public.profiles
  for select
  using (true);

-- Allow authenticated users to insert their own profile
drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
  on public.profiles
  for insert
  to authenticated
  with check (auth.uid() = id);

-- Allow authenticated users to update their own profile
drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles
  for update
  to authenticated
  using (auth.uid() = id)
  with check (auth.uid() = id);

-- TEST ONLY: allow authenticated users to update any profile
-- Required for match result imports to recalculate stats for all players.
-- Remove in production.
drop policy if exists "profiles_update_any" on public.profiles;
create policy "profiles_update_any"
  on public.profiles
  for update
  to authenticated
  using (true)
  with check (true);

-- Optional: prevent deletes unless you want users to delete their profile
-- create policy "profiles_delete_own"
--   on public.profiles
--   for delete
--   to authenticated
--   using (auth.uid() = id);

-- Optional index for public search by username (non-unique)
-- create index if not exists profiles_username_idx on public.profiles (username);
