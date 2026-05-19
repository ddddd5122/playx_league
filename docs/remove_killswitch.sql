-- Full kill-switch removal
-- Use this only if you want to permanently disable beta gating.

-- 1) Remove RLS policy created for app_config
drop policy if exists app_config_select_authenticated on public.app_config;

-- 2) Remove table used by kill-switch
drop table if exists public.app_config;
