-- Applied to the DEV project only. Daily 00:10 UTC call to the Edge Function (JWT verify stays ON).
-- Replace <ANON_KEY> with the project's public anon key at apply time; never commit the real value.
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;
select cron.schedule('gold-ohlc-daily', '10 0 * * *', $$select net.http_post(
  url:='https://<PROJECT_REF>.supabase.co/functions/v1/gold-ohlc-daily',
  headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer <ANON_KEY>'),
  body:='{}'::jsonb)$$);
