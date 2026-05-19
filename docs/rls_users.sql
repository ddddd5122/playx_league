-- Enable RLS on users table if not enabled
alter table public.users enable row level security;

-- Allow authenticated users to insert their own row
create policy "users_insert_own"
  on public.users
  for insert
  to authenticated
  with check (auth.uid() = user_id);

-- Allow authenticated users to update their own row
create policy "users_update_own"
  on public.users
  for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Optional: allow users to read their own row
create policy "users_select_own"
  on public.users
  for select
  to authenticated
  using (auth.uid() = user_id);
