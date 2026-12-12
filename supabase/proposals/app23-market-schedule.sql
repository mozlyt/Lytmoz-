-- MIGRATION: App 23 eCommerce, daily marketplace sync. Agreed with the owner 11 Dec 2026.
-- Turns on two free extensions included with Supabase (pg_cron: run on a timetable; pg_net: call a web address)
-- and schedules one job: every day at 03:17 (Accra) it calls the market-sync function with the token kept in Vault
-- (created by app23-market-more.sql). The function reads up to 25 sources not read in the last 20 hours.
-- To stop it: select cron.unschedule('market-sync-daily');

create extension if not exists pg_cron;
create extension if not exists pg_net;

select cron.schedule('market-sync-daily', '17 3 * * *', $job$
  select net.http_post(
    url := 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/market-sync',
    headers := jsonb_build_object('content-type', 'application/json',
      'x-market-cron', (select decrypted_secret from vault.decrypted_secrets where name = 'market_sync_cron' limit 1)),
    body := '{"scheduled":true}'::jsonb,
    timeout_milliseconds := 120000)
$job$);
