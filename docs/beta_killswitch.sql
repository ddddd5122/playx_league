-- Beta kill-switch config (single row)
create table if not exists public.app_config (
  id text primary key,
  beta_enabled boolean not null default true,
  beta_expires_at timestamptz,
  updated_at timestamptz not null default now()
);

-- Ensure beta row exists with requested deadline:
-- 24.03 04:00 MSK = 2026-03-24T01:00:00Z
insert into public.app_config (id, beta_enabled, beta_expires_at)
values ('beta', true, '2026-03-24T01:00:00Z')
on conflict (id) do update
set beta_enabled = excluded.beta_enabled,
    beta_expires_at = excluded.beta_expires_at,
    updated_at = now();

-- Optional RLS hardening for config reads
alter table public.app_config enable row level security;

drop policy if exists app_config_select_authenticated on public.app_config;
create policy app_config_select_authenticated
  on public.app_config
  for select
  to authenticated
  using (true);

-- Keep writes restricted to service role / SQL console only.
