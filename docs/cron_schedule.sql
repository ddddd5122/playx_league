select cron.schedule('match_watchdog_10s','*/10 * * * * *',$$select public.match_watchdog();$$);
