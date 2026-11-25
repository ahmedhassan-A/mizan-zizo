-- Applied to the DEV project only. Daily 00:10 UTC call to the Edge Function (JWT verify stays ON).
-- Replace <ANON_KEY> with the project's public anon key at apply time; never commit the real value.
-- Key format (grounded in Supabase docs read 2026-11-25, NOT tested against this project):
--  * The function runs with verify_jwt = true (supabase/config.toml). The KB page
--    https://supabase.com/kb/troubleshooting/edge-function-401-error-response says the built-in check wants a LEGACY
--    JWT key (anon / service_role) and fails with "incompatible key format" under asymmetric signing keys.
--  * The reference page https://supabase.com/docs/guides/functions/auth-headers says the check ALSO accepts
--    sb_publishable_/sb_secret_ keys "for migration compatibility", and that such a key does not authenticate a caller.
--  The two pages disagree. Until it is tested on the project, use the legacy anon JWT here (what the dev job used).
--  Supabase says the legacy anon/service_role keys are being deprecated by end of 2026
--  (https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys): switching the key later must be
--  re-verified together with verify_jwt, or this job starts getting 401.
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;
select cron.schedule('gold-ohlc-daily', '10 0 * * *', $$select net.http_post(
  url:='https://<PROJECT_REF>.supabase.co/functions/v1/gold-ohlc-daily',
  headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer <ANON_KEY>'),
  body:='{}'::jsonb)$$);
