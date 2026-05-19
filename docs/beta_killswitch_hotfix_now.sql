-- Hotfix: re-enable beta gate immediately
-- Reason: previous deadline in docs/beta_killswitch.sql is 2026-03-24T01:00:00Z (already expired)

insert into public.app_config (id, beta_enabled, beta_expires_at)
values ('beta', true, now() + interval '30 days')
on conflict (id) do update
set beta_enabled = excluded.beta_enabled,
    beta_expires_at = excluded.beta_expires_at,
    updated_at = now();

-- Verify current state
select id, beta_enabled, beta_expires_at, updated_at
from public.app_config
where id = 'beta';
